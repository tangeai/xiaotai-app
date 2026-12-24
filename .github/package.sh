#!/usr/bin/env bash
set -euo pipefail
umask 077
tmp=$(mktemp -d "$RUNNER_TEMP/mobile.XXXXXXXX")
profile_path=
chain=
cleanup() {
  if [[ -n "$chain" ]]; then
    security list-keychains -d user -s "$original" || true
    security delete-keychain "$chain" || true
  fi
  if [[ -n "$profile_path" ]]; then rm -f "$profile_path"; fi
  rm -rf "$tmp"
  if [[ "$1" == android ]]; then rm -f android/key.properties; fi
}
trap 'cleanup "$1"' EXIT
fail() { echo "::error::$*"; exit 1; }
mkdir dist
if [[ "$1" == android ]]; then
  fields=(STORE STORE_PASSWORD KEY_ALIAS KEY_PASSWORD)
  if [[ -n "$TIRTC_MAVEN_USERNAME" || -n "$TIRTC_MAVEN_PASSWORD" ]]; then
    [[ -n "$TIRTC_MAVEN_USERNAME" && -n "$TIRTC_MAVEN_PASSWORD" ]] || fail "TiRTC Maven 用户名和密码必须成对配置"
  fi
else
  python3 .github/check_ios.py
  fields=(CERT CERT_PASSWORD PROFILE)
fi
count=0
for field in "${fields[@]}"; do
  if [[ -n "${!field}" ]]; then count=$((count+1)); fi
done
if [[ "$SIGN" != true || $count == 0 ]]; then
  echo "::warning::未请求签名或未配置 $1 签名材料，仅生成测试产物"
  if [[ "$1" == android ]]; then
    echo KIND=debug-test >> "$GITHUB_ENV"
    flutter build apk --debug || fail "测试 APK 构建失败，若 Maven 返回 401/403 请检查 TIRTC_MAVEN_*"
    python3 .github/check_android.py build/app/outputs/flutter-apk/app-debug.apk
    cp build/app/outputs/flutter-apk/app-debug.apk "dist/$NAME-debug-test.apk"
  else
    echo KIND=unsigned-test >> "$GITHUB_ENV"
    flutter build ios --release --no-codesign
    python3 .github/check_ios.py build/ios/iphoneos/Runner.app
    ditto -c -k --keepParent build/ios/iphoneos/Runner.app "dist/$NAME-unsigned-test.app.zip"
  fi
  exit 0
fi
[[ $count == ${#fields[@]} ]] || fail "$1 签名材料不完整，请核对 docs/mobile-release.md 中全部必填 Secrets"
echo KIND=signed >> "$GITHUB_ENV"
if [[ "$1" == android ]]; then
  echo "$STORE" | base64 --decode > "$tmp/release.jks" || fail "ANDROID_KEYSTORE_BASE64 无效"
  python3 - "$tmp/release.jks" <<'PY'
import os, sys
values = dict(storeFile=sys.argv[1], storePassword=os.environ['STORE_PASSWORD'],
              keyAlias=os.environ['KEY_ALIAS'], keyPassword=os.environ['KEY_PASSWORD'])
with open('android/key.properties', 'x') as f:
    for key, value in values.items():
        encoded = value.encode('utf-16-be').hex()
        f.write(key + '=' + ''.join('\\u'+encoded[i:i+4] for i in range(0,len(encoded),4)) + '\n')
PY
  unset STORE STORE_PASSWORD KEY_ALIAS KEY_PASSWORD
  flutter build apk --release || fail "正式 APK 失败，请检查密钥库、别名、密码及 Maven 权限"
  python3 .github/check_android.py build/app/outputs/flutter-apk/app-release.apk
  flutter build appbundle --release
  apk=build/app/outputs/flutter-apk/app-release.apk
  aab=build/app/outputs/bundle/release/app-release.aab
  signer=$(find "$ANDROID_HOME/build-tools" -name apksigner | sort -V | tail -1)
  "$signer" verify --print-certs "$apk" > "$tmp/check"
  if grep -qi 'CN=Android Debug' "$tmp/check"; then fail "禁止使用 Android Debug 证书"; fi
  jarsigner -verify "$aab" | grep 'jar verified' >/dev/null
  cp "$apk" "dist/$NAME-signed.apk"
  cp "$aab" "dist/$NAME-signed.aab"
else
  echo "$CERT" | base64 -D > "$tmp/dist.p12" || fail "IOS_P12_BASE64 无效"
  echo "$PROFILE" | base64 -D > "$tmp/profile" || fail "IOS_PROFILE_BASE64 无效"
  unset CERT PROFILE
  security cms -D -i "$tmp/profile" > "$tmp/info.plist" || fail "描述文件无效"
  read_profile() { /usr/libexec/PlistBuddy -c "Print :$1" "$tmp/info.plist"; }
  team=$(read_profile TeamIdentifier:0)
  uuid=$(read_profile UUID)
  bundle=chat.xiaotai.app
  [[ "$uuid" =~ ^[A-Fa-f0-9-]+$ && "$team" =~ ^[A-Z0-9]+$ ]] || fail "无效的描述文件 UUID 或 Team ID"
  [[ "$(read_profile Entitlements:application-identifier)" == "$(read_profile ApplicationIdentifierPrefix:0).$bundle" ]] || fail "描述文件与 $bundle 不匹配"
  profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
  mkdir -p "$profiles"
  profile_path="$profiles/$uuid.mobileprovision"
  cp "$tmp/profile" "$profile_path"
  original=$(security default-keychain -d user | tr -d ' "')
  chain="$tmp/mobile.keychain-db"
  pass=$(openssl rand -hex 24)
  security create-keychain -p "$pass" "$chain"
  security unlock-keychain -p "$pass" "$chain"
  security import "$tmp/dist.p12" -k "$chain" -P "$CERT_PASSWORD" -T /usr/bin/codesign >/dev/null || fail "P12 或密码无效"
  unset CERT_PASSWORD
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$pass" "$chain" >/dev/null
  security list-keychains -d user -s "$chain" "$original"
  # Scope manual signing to Runner, leaving Pods and RunnerTests alone.
  sed -i '' "/PRODUCT_BUNDLE_IDENTIFIER = $bundle;/a\\
        DEVELOPMENT_TEAM = $team; CODE_SIGN_STYLE = Manual; CODE_SIGN_IDENTITY = \"Apple Distribution\"; PROVISIONING_PROFILE = \"$uuid\";
  " ios/Runner.xcodeproj/project.pbxproj
  python3 - "$tmp/export.plist" "$team" "$bundle" "$uuid" <<'PY'
import plistlib, sys
path, team, bundle, uuid = sys.argv[1:]
with open(path, 'wb') as f:
    plistlib.dump(dict(method='app-store-connect', destination='export', teamID=team,
                       signingStyle='manual', signingCertificate='Apple Distribution',
                       provisioningProfiles={bundle: uuid}, manageAppVersionAndBuildNumber=False), f)
PY
  flutter build ipa --release --export-options-plist="$tmp/export.plist" || fail "请检查 Apple Distribution 证书与 App Store 描述文件"
  python3 .github/check_ios.py build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app
  cp build/ios/ipa/*.ipa "dist/$NAME-signed.ipa" || fail "未导出唯一 IPA，请检查签名配置"
fi
