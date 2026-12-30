"""Verify Runner identity on macOS before signing and after unsigned builds."""

import json
import subprocess
import sys
from pathlib import Path

BUNDLE = "chat.xiaotai.app"
NAMES = {"en": "XiaoTai", "zh": "探鸽小钛"}


def read_plist(path):
    return json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path]))


def check(actual, expected, field):
    if actual != expected:
        sys.exit(f"{field}: expected {expected!r}, got {actual!r}")


def check_info(folder, identifier):
    info = read_plist(folder / "Info.plist")
    check(info["CFBundleIdentifier"], identifier, folder)
    for key in ("CFBundleDisplayName", "CFBundleName"):
        check(info[key], NAMES["en"], key)
        for locale, name in NAMES.items():
            path = folder / f"{locale}.lproj/InfoPlist.strings"
            check(read_plist(path).get(key), name, path)


if __name__ == "__main__":
    project = read_plist("ios/Runner.xcodeproj/project.pbxproj")
    objects = project["objects"]
    targets = {objects[t]["name"]: objects[t] for t in objects[project["rootObject"]]["targets"]}
    for name, identifier in (("Runner", BUNDLE), ("RunnerTests", BUNDLE + ".RunnerTests")):
        configs = objects[targets[name]["buildConfigurationList"]]["buildConfigurations"]
        settings = {objects[c]["name"]: objects[c]["buildSettings"] for c in configs}
        for config in ("Debug", "Profile", "Release"):
            check(settings[config]["PRODUCT_BUNDLE_IDENTIFIER"], identifier, f"{name} {config}")

    check_info(Path("ios/Runner"), "$(PRODUCT_BUNDLE_IDENTIFIER)")
    if len(sys.argv) > 1:
        check_info(Path(sys.argv[1]), BUNDLE)
