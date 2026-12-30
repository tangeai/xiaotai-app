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
    mapped = []
    paths = set()
    for number, line in enumerate(coverage.splitlines(), 1):
        if "TC-APP-" not in line:
            continue
        where = f"req-coverage.md:{number}"
        cells = [cell.strip() for cell in line.split("|")]
        if len(cells) != 7 or cells[0] or cells[-1]:
            sys.exit(f"{where} 追踪表应有五列")
        req, case, layer, scripts, status = cells[1:-1]
        match = re.fullmatch(r"\[(TC-APP-([A-Z]+)-\d{3})\]\(([^)]+)\) .+", case)
        if not match:
            sys.exit(f"{where} 用例链接格式错误")
        tc, module, link = match.groups()
        if (not re.fullmatch(rf"REQ-{module}-\d{{2}}", req)
                or link != f"test-cases/{module}.md#{tc.lower()}"
                or f"### {tc}\n" not in (DOCS / "test-cases" / f"{module}.md").read_text(encoding="utf-8")):
            sys.exit(f"{where} 需求或用例链接错误 {tc}")
        if status not in ("已自动化", "待补齐", "仅 L2 手工"):
            sys.exit(f"{where} 未知状态 {status}")
        level = "L2" if status == "仅 L2 手工" else "L1"
        if layer not in (level, "L0 / " + level):
            sys.exit(f"{where} 层级与状态不符")
        smoke = layer.startswith("L0")
        if smoke:
            mapped.append(tc)
        if status != "已自动化":
            if scripts != "—":
                sys.exit(f"{where} 待验行不应列自动化脚本")
            if smoke:
                print("需另验", tc, status)
            continue
        for item in scripts.split("<br>"):
            entry = re.fullmatch(r"\[([^\]]+)\]\(\.\./\.\./([^)]+)\)", item.strip())
            if not entry:
                sys.exit(f"{where} 脚本链接格式错误 {item}")
            label, script = entry.groups()
            dart = re.fullmatch(r"test/(?:\w+/)*\w+_test\.dart", script)
            allowed = (*GATES, "tool/release_check.dart")
            if not smoke:
                allowed += ("test/features/auth/captcha_bridge.test.cjs",)
            if (not dart and script not in allowed) or label != Path(script).name or not (ROOT / script).is_file():
                sys.exit(f"{where} 无效脚本 {script}")
            if smoke and dart:
                paths.add(script)
    if not ids or sorted(ids) != sorted(mapped) or len(mapped) != len(set(mapped)):
        sys.exit("L0 用例编号缺失、重复或与追踪表不一致")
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
        run(sys.executable, "-B", "docs/testing/test_run.py")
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
