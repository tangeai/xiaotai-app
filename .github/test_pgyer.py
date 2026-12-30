"""Offline regression tests. No requests or real packages."""
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import unittest
from unittest.mock import patch
import pgyer as p


class Transport(unittest.TestCase):
    @patch("pgyer.request")
    def test_cos(self, request):
        token = dict(key="k", endpoint="https://upload.cos.ap-shanghai.myqcloud.com",
                     params={"key": "k", "signature": "fixture", "x-cos-security-token": "fixture"})
        with tempfile.NamedTemporaryFile() as f:
            apk = Path(f.name)
            for diff in [dict(key="other"), dict(endpoint="https://example.com")]:
                with self.assertRaises(p.Stop):
                    p.upload(dict(token, **diff), apk)
            request.assert_not_called()
            p.upload(token, apk)
            self.assertIn(b'name="file"', request.call_args.args[1])
            self.assertNotIn(b'_api_key', request.call_args.args[1])
            request.side_effect = TimeoutError()
            with self.assertRaises(TimeoutError):
                p.upload(token, apk)
            self.assertEqual(request.call_count, 2)


class AndroidTarget(unittest.TestCase):
    def test_pins(self):
        self.assertEqual(p.APP, "chat.xiaotai.app")
        self.assertEqual(p.SHORT, "xiaotaichat-android")
        self.assertRegex(p.APP_KEY_SHA256, r"^[0-9a-f]{64}$")


class Distribution(unittest.TestCase):
    def setUp(self):
        env = patch.dict(os.environ, PGYER_APP_KEY="fixture", PGYER_INSTALL_PASSWORD="fixture")
        env.start()
        self.addCleanup(env.stop)
        patch.object(p, "APP_KEY_SHA256", p.hashlib.sha256(b"fixture").hexdigest()).start()
        self.old = dict(buildKey="old", buildType=2, buildIdentifier=p.APP,
                        buildVersion="1.0.0", buildVersionNo="4", buildShortcutUrl=p.SHORT)
        self.new = dict(self.old, buildKey="new", buildVersionNo="5")
        self.upload = patch.object(p, "upload").start()
        self.api = patch.object(p, "api").start()
        self.addCleanup(patch.stopall)

    def send(self, *responses, number=5, mode="2"):
        self.api.side_effect = [{"code": r} if isinstance(r, int) else {"code": 0, "data": r}
                                for r in responses]
        p.publish(Path("fixture"), ("1.0.0", number), mode, "notes")

    @patch("pgyer.time.sleep")
    def test_success(self, sleep):
        self.send(self.old, self.old, {"key": "k"}, 1246, 1247, self.new, self.new, self.new)
        self.assertEqual(sleep.call_count, 2)
        self.upload.assert_called_once()
        args = self.api.call_args_list[2].kwargs
        self.assertEqual(args, dict(buildType="android", buildUpdateDescription="notes",
                                    buildInstallType="2", buildPassword="fixture"))

    def test_public_upgrade(self):
        current = dict(self.old, buildInstallType=1)
        updated = dict(self.new, buildInstallType=1)
        for number in (3, 4):
            with self.assertRaises(p.Stop):
                self.send(current, current, number=number, mode="1")
        self.upload.assert_not_called()
        self.api.reset_mock()
        self.send(current, current, {"key": "k"}, updated, updated, updated, mode="1")
        self.upload.assert_called_once()
        args = self.api.call_args_list[2].kwargs
        self.assertEqual(args["buildInstallType"], "1")
        self.assertNotIn("buildPassword", args)

    def test_wrong_app_or_repeat(self):
        for diff in [dict(buildKey="other"), dict(buildType=1), dict(buildIdentifier="other"),
                     dict(buildShortcutUrl="xiaotaichat"), dict(buildInstallType=3)]:
            with self.assertRaises(p.Stop):
                self.send(self.old, dict(self.old, **diff))
        with self.assertRaises(p.Stop):
            self.send(self.new, self.new)
        self.upload.assert_not_called()

    def test_stop_on_error(self):
        for code in (1216, 1248, 1249, 500):
            with self.assertRaises(p.Stop):
                self.send(self.old, self.old, {"key": "k"}, code)
        with self.assertRaises(p.Stop):
            self.send(self.old, self.old, {"key": "k"}, self.new, self.old, self.old)
        with self.assertRaises(p.Stop):
            self.send(self.old, self.old, {"key": "k"}, self.old)

    @patch("pgyer.time.monotonic", side_effect=[0, 181])
    def test_timeout(self, clock):
        with self.assertRaises(p.Stop):
            self.send(self.old, self.old, {"key": "k"})
        self.upload.assert_called_once()

    def test_unverified_target(self):
        for field, value in [("SHORT", ""), ("SHORT", "xiaotaichat"),
                             ("APP_KEY_SHA256", ""), ("APP_KEY_SHA256", "0"*64)]:
            with patch.object(p, field, value), self.assertRaises(p.Stop):
                self.send()
        self.api.assert_not_called()
        self.upload.assert_not_called()

    def test_legacy_application(self):
        legacy = dict(self.old, buildIdentifier="com.tangeai.thingconnect")
        with self.assertRaises(p.Stop):
            self.send(legacy, legacy)
        self.upload.assert_not_called()

    def test_signature_and_manifest(self):
        with tempfile.TemporaryDirectory() as d, patch.dict(os.environ, ANDROID_HOME=d, JAVA_HOME=d):
            (Path(d) / "build-tools/35.0.0").mkdir(parents=True)
            cert = "Signer #1 certificate SHA-256 digest: " + "a"*64
            info = f"package: name='{p.APP}' versionCode='5' versionName='1.0.0'"
            v2 = "V2 Signer: certificate SHA-256 digest: " + "a"*64
            for valid in (cert, v2):
                with patch("pgyer.subprocess.run") as run:
                    run.side_effect = [subprocess.CompletedProcess([], 0, s) for s in (valid, info)]
                    p.verify("fixture", ("1.0.0", 5), "a"*64)
            for invalid in (v2[:-1]+"b", v2[:-1], v2.replace("V2", "Unknown"),
                            v2+"\n"+cert, v2+"\nCN=Android Debug"):
                with patch("pgyer.subprocess.run") as run, self.assertRaises(p.Stop):
                    run.return_value = subprocess.CompletedProcess([], 0, invalid)
                    p.verify("fixture", ("1.0.0", 5), "a"*64)
            for bad_cert, bad_info in [(cert+"\nCN=Android Debug", info), ("", info),
                                       (cert, info.replace("versionCode='5'", "versionCode='4'")),
                                       (cert, info+"\napplication-debuggable"),
                                       (cert, info.replace(p.APP, "com.tangeai.thingconnect"))]:
                with patch("pgyer.subprocess.run") as run, self.assertRaises(p.Stop):
                    run.side_effect = [subprocess.CompletedProcess([], 0, s) for s in (bad_cert, bad_info)]
                    p.verify("fixture", ("1.0.0", 5), "a"*64)

    def test_android_only(self):
        workflow = Path(".github/workflows/mobile.yml").read_text()
        android, rest = workflow.split("  package-android:\n")[1].split("  package-ios:\n")
        ios, publish = rest.split("  distribute-android:\n")
        self.assertNotIn("IOS_", android + publish)
        self.assertIn("bash .github/package.sh android", android)
        self.assertIn("github.event_name != 'workflow_dispatch' || !inputs.android_only", ios)
        self.assertIn("needs: [source, package-android]", publish)
        self.assertIn("needs.package-android.result == 'success'", publish)
        self.assertIn("name: Xiaotai-${{ env.VERSION }}-android-signed", publish)
        self.assertNotIn("package-ios", publish)

    def assert_outputs(self, output, version, sign, publish):
        if publish is None:
            self.assertEqual(output, "")
            return
        self.assertEqual(output.splitlines(), [
            "publish=" + str(publish).lower(),
            "version=" + version,
            "sign=" + str(sign).lower(),
        ])

    def test_duplicate_publish_is_rejected(self):
        output = "publish=false\nversion=1.0.0+8\nsign=false\npublish=true\n"
        with self.assertRaises(AssertionError):
            self.assert_outputs(output, "1.0.0+8", False, False)

    def test_source_gate(self):
        source = Path(".github/workflows/mobile.yml").read_text().split("        run: |\n", 1)[1]
        script = textwrap.dedent(source.split("\n  package-android:", 1)[0])
        v = next(line.split()[1] for line in Path("pubspec.yaml").read_text().splitlines()
                 if line.startswith("version:"))
        for status in (1, 128):
            with self.subTest(ancestor_status=status), tempfile.NamedTemporaryFile() as f:
                env = dict(GITHUB_OUTPUT=f.name, GITHUB_REF="refs/tags/v"+v,
                           GITHUB_EVENT_NAME="workflow_dispatch", REQUEST="true", SIGN="true",
                           ANCESTOR_STATUS=str(status))
                stub = 'git() { echo "$*"; return "$ANCESTOR_STATUS"; }\n'
                result = subprocess.run(["bash", "-ec", stub + script], env=env,
                                        capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("merge-base --is-ancestor HEAD refs/remotes/origin/main",
                              result.stdout.splitlines())
                self.assertIn("标签提交未合入 main", result.stdout)
                self.assertEqual(Path(f.name).read_text(), "")
        for event, ref, sign, request, expected in [
            ("workflow_dispatch", "heads/dev", False, False, False),
            ("push", "tags/v"+v, True, False, False),
            ("push", "tags/v"+v.split("+")[0], True, False, False),
            ("push", "tags/v"+v, True, True, False),
            ("workflow_dispatch", "tags/v"+v, True, True, True),
            ("workflow_dispatch", "tags/v"+v.split("+")[0], True, True, True),
            ("push", "tags/vwrong", True, False, None),
            ("workflow_dispatch", "heads/dev", True, True, None),
            ("workflow_dispatch", "heads/main", True, True, True),
            ("workflow_dispatch", "heads/main", False, True, None),
            ("workflow_dispatch", "heads/main", True, False, False),
            ("workflow_dispatch", "heads/main", False, False, False),
            ("pull_request", "pull/1/merge", False, False, False),
        ]:
            with tempfile.NamedTemporaryFile() as f:
                env = dict(GITHUB_OUTPUT=f.name, GITHUB_REF="refs/"+ref,
                           GITHUB_EVENT_NAME=event, REQUEST=str(request).lower(), SIGN=str(sign).lower())
                rc = subprocess.run(["bash", "-ec", "git() { return 0; }\n"+script],
                                    env=env, capture_output=True).returncode
                self.assertEqual(rc == 0, expected is not None)
                self.assert_outputs(Path(f.name).read_text(), v, sign, expected)


if __name__ == "__main__":
    unittest.main()
