"""Local-only SOP checks. Never invoke workflows, packaging or integration tests."""
import argparse
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import time

DOCS = Path(__file__).resolve().parent
ROOT = DOCS.parents[1]
GATES = (".github/test_release.py", ".github/test_pgyer.py", ".github/test_app_names.py")


def smoke_paths():
    checklist = (DOCS / "smoke-checklist.md").read_text(encoding="utf-8")
    coverage = (DOCS / "req-coverage.md").read_text(encoding="utf-8")
    ids = re.findall(r"\[(TC-APP-[A-Z]+-\d{3})\]", checklist)
    rows = [line for line in coverage.splitlines() if "| L0 / " in line]
    mapped = re.findall(r"\[(TC-APP-[A-Z]+-\d{3})\]", "\n".join(rows))
    if not ids or sorted(ids) != sorted(mapped) or len(mapped) != len(set(mapped)):
        sys.exit("L0 用例编号缺失、重复或与追踪表不一致")
    paths = set()
    for row in rows:
        if not row.endswith("| 已自动化 |"):
            print("需另验", row.split("]")[0].split("[")[-1], row.split("|")[-2].strip())
            continue
        scripts = re.findall(r"\]\(\.\./\.\./([^)]+)\)", row)
        if not scripts:
            sys.exit(f"自动化行缺少脚本 {row}")
        for script in scripts:
            if script in (*GATES, "tool/release_check.dart"):
                continue
            if not re.fullmatch(r"test/(?:\w+/)*\w+_test\.dart", script) or not Path(script).is_file():
                sys.exit(f"请核对 L0 脚本 {script}")
            paths.add(script)
    if not paths:
        sys.exit("没有可运行的 L0 Flutter 文件")
    return sorted(paths)


def run(*args):
    start = time.monotonic()
    print("+", *args, flush=True)
    result = subprocess.run(args)
    print(f"退出 {result.returncode} · {time.monotonic() - start:.2f}s", flush=True)
    if result.returncode:
        sys.exit(result.returncode)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", choices=("l0", "l1"))
    suite = parser.parse_args().suite
    os.chdir(ROOT)
    tools = ["bash", "flutter", "dart"]
    if suite == "l1":
        tools.append("node")
    missing = [cmd for cmd in tools if not shutil.which(cmd)]
    if missing:
        sys.exit("请先加入 PATH：" + ", ".join(missing))
    mac = platform.system() == "Darwin"
    if mac and suite == "l1":
        developer = os.environ.setdefault("DEVELOPER_DIR", "/Applications/Xcode.app/Contents/Developer")
        if not (Path(developer) / "usr/bin/xcodebuild").is_file():
            sys.exit("请将 DEVELOPER_DIR 指向完整 Xcode 的 Contents/Developer")
    os.environ["PUB_HOSTED_URL"] = "https://pub.flutter-io.cn"
    files = smoke_paths()
    run("flutter", "pub", "get", "--offline", "--enforce-lockfile")
    run("dart", "run", "build_runner", "build")
    if suite == "l1":
        run("dart", "format", "--output=none", "--set-exit-if-changed",
            "lib", "test", "integration_test", "tool")
        run("flutter", "analyze", "--no-pub")
        files = []
    run("flutter", "test", "--no-pub", *files)
    run("dart", "run", "tool/release_check.dart")
    for path in (".github/package.sh", ".github/install-pods.sh"):
        run("bash", "-n", path)
    for path in GATES:
        run(sys.executable, "-B", path)
    if suite == "l1":
        run("node", "--test", "test/features/auth/captcha_bridge.test.cjs")
        if mac:
            run("bash", "test/ios/check_iosurface.sh")
        else:
            print("CoreVideo 本地未跑，请查 iOS CI")
    print("仅本地自动化完成。请逐项核对冒烟手工部分和同 SHA CI。")


if __name__ == "__main__":
    start = time.monotonic()
    try:
        main()
    finally:
        print(f"总耗时 {time.monotonic() - start:.2f}s")
