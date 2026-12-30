"""Offline Release API fixtures and the actual Mobile packages request logic."""
import io
import json
import os
import re
from pathlib import Path
import unittest
from unittest.mock import patch

import check_release as gate

VERSION = "1.0.0+8"
TAG = "v" + VERSION
SHA = "a" * 40
OTHER = "b" * 40
MAIN = "refs/heads/main"
SOURCE = "Commit " + SHA + "\n"
COMMIT = dict(type="commit", sha=SHA)
WORKFLOW = Path(__file__).parent / "workflows/mobile.yml"


class Release(unittest.TestCase):
    def setUp(self):
        self.api = patch.object(gate, "get").start()
        self.addCleanup(patch.stopall)
        self.release = dict(tag_name=TAG, draft=False, prerelease=False,
                            published_at="2025-01-01T00:00:00Z", target_commitish="main")
        self.ref = dict(ref="refs/tags/" + TAG, object=COMMIT)

    def check(self, ref=MAIN, source=SOURCE, repo=gate.REPO):
        return gate.check(repo, ref, VERSION, SHA, source)

    def test_lightweight_main_exact_version(self):
        self.api.side_effect = [self.release, self.ref]
        self.assertEqual(self.check(), TAG)
        self.assertEqual([c.args[0] for c in self.api.call_args_list],
                         ["releases/tags/v1.0.0%2B8", "git/ref/tags/v1.0.0%2B8"])

    def test_annotated_dispatch(self):
        for tag in (TAG, "v1.0.0"):
            ref = "refs/tags/" + tag
            self.api.side_effect = [dict(self.release, tag_name=tag),
                                    dict(ref=ref, object=dict(type="tag", sha=OTHER)),
                                    dict(sha=OTHER, object=COMMIT)]
            self.assertEqual(self.check(ref), tag)
            self.api.assert_called_with("git/tags/" + OTHER)

    def test_nested_tags_require_matching_final_commit(self):
        inner = "c" * 40
        for final in (SHA, "d" * 40):
            with self.subTest(final=final):
                self.api.reset_mock()
                self.api.side_effect = [
                    dict(self.release, target_commitish=SHA),
                    dict(self.ref, object=dict(type="tag", sha=OTHER)),
                    dict(sha=OTHER, object=dict(type="tag", sha=inner)),
                    dict(sha=inner, object=dict(type="commit", sha=final)),
                ]
                if final == SHA:
                    self.assertEqual(self.check(), TAG)
                else:
                    with self.assertRaisesRegex(gate.Blocked, "指向的提交"):
                        self.check()
                self.assertEqual([c.args[0] for c in self.api.call_args_list[2:]],
                                 ["git/tags/" + OTHER, "git/tags/" + inner])

    def test_cyclic_tag_resolution_is_bounded(self):
        tag = dict(type="tag", sha=OTHER)
        self.api.side_effect = [self.release, dict(self.ref, object=tag),
                                *[dict(sha=OTHER, object=tag)] * 10]
        with self.assertRaisesRegex(gate.Blocked, "嵌套过深"):
            self.check()
        self.assertEqual(self.api.call_count, 12)

    def test_untrusted_source(self):
        for args in (dict(repo="fork/app"), dict(ref="refs/heads/dev"),
                     dict(ref="refs/tags/v1.0.0+7"), dict(source="Commit " + OTHER)):
            with self.subTest(args=args), self.assertRaises(gate.Blocked):
                self.check(**args)
        self.api.assert_not_called()

    def test_unpublished_or_wrong_release(self):
        for change in (dict(draft=True), dict(prerelease=True), dict(draft=0),
                       dict(tag_name="v1.0.0"), dict(published_at=None),
                       dict(published_at="bad"), dict(published_at="2099-01-01T00:00:00Z")):
            self.api.side_effect = [dict(self.release, **change), self.ref]
            with self.subTest(change=change), self.assertRaises(gate.Blocked):
                self.check()
        for key in ("draft", "prerelease", "tag_name", "published_at"):
            self.api.side_effect = [{k: v for k, v in self.release.items() if k != key}, self.ref]
            with self.assertRaises(gate.Blocked):
                self.check()

    def test_wrong_commit_even_when_target_commitish_matches(self):
        annotated = dict(self.ref, object=dict(type="tag", sha=OTHER))
        self.release["target_commitish"] = SHA
        for objects in ([dict(self.ref, ref="refs/tags/v1.0.0")],
                        [dict(self.ref, object=dict(type="commit", sha=OTHER))],
                        [dict(self.ref, object=dict(type="tree", sha=SHA))],
                        [annotated, dict(sha=SHA, object=COMMIT)],
                        [annotated, dict(sha=OTHER, object=dict(type="commit", sha=OTHER))]):
            self.api.side_effect = [self.release, *objects]
            with self.assertRaises(gate.Blocked):
                self.check()


class Transport(unittest.TestCase):
    @patch.dict(os.environ, GH_TOKEN="fixture")
    @patch("http.client.HTTPSConnection")
    def test_fail_closed(self, connect):
        conn = connect.return_value
        for status in (301, 403, 404, 500):
            conn.getresponse.return_value.status = status
            with self.assertRaises(gate.Blocked):
                gate.get("releases/tags/v1.0.0")
        connect.assert_called_with("api.github.com", timeout=15)
        self.assertEqual(conn.request.call_args.args[:2],
                         ("GET", "/repos/tangeai/xiaotai-app/releases/tags/v1.0.0"))
        response = io.BytesIO(b"invalid")
        response.status = 200
        conn.getresponse.return_value = response
        with self.assertRaises(json.JSONDecodeError):
            gate.get("git/ref/tags/v1.0.0")
        conn.getresponse.side_effect = TimeoutError
        with self.assertRaises(TimeoutError):
            gate.get("git/ref/tags/v1.0.0")


class Workflow(unittest.TestCase):
    def assert_release_required(self, workflow):
        job = workflow.split("\n  distribute-android:\n", 1)[1]
        self.assertNotIn("continue-on-error", job)
        condition = job.split("    if: >-\n", 1)[1].split("\n    runs-on:", 1)[0]
        self.assertEqual(" ".join(condition.split()), (
            "${{ github.event_name == 'workflow_dispatch' && "
            "needs.package-android.result == 'success' && "
            "needs.source.outputs.publish == 'true' && needs.source.outputs.sign == 'true' && "
            "github.repository == 'tangeai/xiaotai-app' }}"
        ))
        # The last two steps must be separate and unconditional. GitHub then
        # applies its default success() check to the upload step.
        steps = re.split(r"^      - ", job.split("    steps:\n", 1)[1], flags=re.M)[1:]
        download, gate_step, upload = steps[-3:]
        self.assertIn("        uses: actions/download-artifact@", download)
        for script in ("check_release", "pgyer"):
            self.assertEqual(workflow.count(f".github/{script}.py"), 1)
        self.assertRegex(gate_step, (
            r"\Aname: [^\n]+\n"
            r"        env:\n"
            r"          GH_TOKEN: \$\{\{ github\.token \}\}\n"
            r"        run: python3 \.github/check_release\.py\n\Z"
        ))
        self.assertRegex(upload, (
            r"\Aname: [^\n]+\n"
            r"        env:\n"
            r"(?:          [A-Z0-9_]+: [^\n]+\n)+"
            r"        run: python3 \.github/pgyer\.py\n?\Z"
        ))
        self.assertIn("          PGYER_API_KEY: ", upload)

    def test_only_upload_follows_gate(self):
        self.assert_release_required(WORKFLOW.read_text())

    def test_ignored_gate_or_unconditional_upload_is_rejected(self):
        workflow = WORKFLOW.read_text()
        gate_run = "run: python3 .github/check_release.py"
        upload_run = "run: python3 .github/pgyer.py"
        for old, new in [
            (gate_run, gate_run + " || true"),
            (gate_run, "if: false\n        " + gate_run),
            (gate_run, "continue-on-error: true\n        " + gate_run),
            (upload_run, "if: always()\n        " + upload_run),
        ]:
            with self.subTest(change=new), self.assertRaises(AssertionError):
                self.assert_release_required(workflow.replace(old, new))


if __name__ == "__main__":
    unittest.main()
