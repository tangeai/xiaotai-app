"""Ensure missing localized resources never pass via fallback labels."""
import unittest
from pathlib import Path
from unittest.mock import patch

import check_android
import check_ios


class AppNames(unittest.TestCase):
    def test_android(self):
        info = """package: name='chat.xiaotai.app' versionCode='7'
launchable-activity: name='chat.xiaotai.app.MainActivity' label=''
application-label:'XiaoTai'
application-label-zh:'探鸽小钛'
"""
        check_android.check_apk(info)
        for key in ("XiaoTai", "探鸽小钛", "application-label-zh", "MainActivity"):
            with self.subTest(key=key), self.assertRaises(SystemExit):
                check_android.check_apk(info.replace(key, "wrong"))

    def test_ios(self):
        def info(name):
            return dict(CFBundleName=name, CFBundleDisplayName=name,
                        CFBundleIdentifier=check_ios.BUNDLE)

        folder = Path("Runner.app")
        for locale in ("en", "zh"):
            for key in ("CFBundleName", "CFBundleDisplayName"):
                resources = {folder / "Info.plist": info("XiaoTai"),
                             folder / "en.lproj/InfoPlist.strings": info("XiaoTai"),
                             folder / "zh.lproj/InfoPlist.strings": info("探鸽小钛")}
                with patch.object(check_ios, "read_plist", resources.__getitem__):
                    check_ios.check_info(folder, check_ios.BUNDLE)
                    del resources[folder / f"{locale}.lproj/InfoPlist.strings"][key]
                    with self.assertRaises(SystemExit):
                        check_ios.check_info(folder, check_ios.BUNDLE)


if __name__ == "__main__":
    unittest.main()
