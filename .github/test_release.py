"""Offline Release API fixtures and the actual Mobile packages request logic."""
import io
import json
import os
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
    def test_only_upload_follows_gate(self):
        workflow = WORKFLOW.read_text()
        self.assertEqual(workflow.count("python3 .github/pgyer.py"), 1)
        job = workflow.split("  distribute-android:", 1)[1]
        self.assertIn("github.event_name == 'workflow_dispatch'", job)
        self.assertIn("needs.source.outputs.sign == 'true'", job)
        self.assertIn("needs.source.outputs.publish == 'true'", job)
        self.assertLess(job.index("actions/download-artifact"), job.index("check_release.py"))
        self.assertLess(job.index("check_release.py"), job.index("PGYER_API_KEY"))
        self.assertLess(job.index("PGYER_API_KEY"), job.index("pgyer.py"))
        self.assertNotIn("continue-on-error", job)


if __name__ == "__main__":
    unittest.main()
