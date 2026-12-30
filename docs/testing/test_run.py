"""Exercise only the local planner and exit propagation, with no SDK or network."""
import contextlib
import io
from pathlib import Path
import unittest
from unittest.mock import patch

import run


class Planner(unittest.TestCase):
    def plan(self, transform):
        read = Path.read_text

        def fixture(path, **kwargs):
            body = read(path, **kwargs)
            if path.name != "req-coverage.md":
                return body
            row, = (line for line in body.splitlines() if "[TC-APP-AUTH-001]" in line)
            return body.replace(row, transform(row))

        with patch.object(Path, "read_text", fixture), contextlib.redirect_stdout(io.StringIO()):
            return run.smoke_paths()

    def test_spaces_preserve_the_complete_plan(self):
        expected = self.plan(lambda row: row)
        self.assertIn("test/features/auth/auth_validators_test.dart", expected)
        self.assertEqual(self.plan(lambda row: row + " "), expected)
        self.assertEqual(self.plan(lambda row: row.replace("|", "  |  ")), expected)

    def test_one_bad_link_among_many_stops_the_run(self):
        for replacement in ("../missing.dart", "../../test/missing_test.dart", "broken"):
            with self.subTest(path=replacement), self.assertRaisesRegex(SystemExit, "脚本"):
                self.plan(lambda row: row.replace(
                    "../../test/features/auth/auth_validators_test.dart", replacement))

    def test_invalid_status_or_column_stops_the_run(self):
        with self.assertRaisesRegex(SystemExit, "未知状态"):
            self.plan(lambda row: row.replace("已自动化", "未知"))
        with self.assertRaisesRegex(SystemExit, "五列"):
            self.plan(lambda row: row + "多余列 |")

    def test_subprocess_exit_code_is_preserved(self):
        with patch.object(run.subprocess, "run") as child, contextlib.redirect_stdout(io.StringIO()):
            child.return_value.returncode = 17
            with self.assertRaises(SystemExit) as error:
                run.run("fixture")
            self.assertEqual(error.exception.code, 17)


if __name__ == "__main__":
    unittest.main()
