"""Check the installed application ID and launcher in the merged APK manifest."""
import os
from pathlib import Path
import re
import subprocess
import sys

APP = "chat.xiaotai.app"


def check_apk(info):
    if not info.startswith(f"package: name='{APP}' ") or not any(
        line.startswith(f"launchable-activity: name='{APP}.MainActivity' ") for line in info.splitlines()
    ):
        sys.exit("Unexpected Android package or launcher")

    labels = dict(re.findall(r"^application-label([^:]*):'([^']*)'", info, re.M))
    if labels.get("") != "XiaoTai" or labels.get("-zh") != "探鸽小钛":
        sys.exit("Unexpected or missing English/Chinese application label")


if __name__ == "__main__":
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools"
    latest = max((p for p in tools.iterdir() if re.fullmatch(r"\d+\.\d+\.\d+", p.name)),
                 key=lambda p: tuple(map(int, p.name.split("."))))
    info = subprocess.check_output([latest / "aapt", "dump", "badging", sys.argv[1]], text=True)
    check_apk(info)
