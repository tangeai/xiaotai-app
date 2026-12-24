# xiaotai-app
app for xiaotai

## XiaoTai.Chat Flutter

Android and iOS client for XiaoTai.Chat.

Verified toolchain: Flutter 3.41.6 / Dart 3.11.4. The effective minimum
platforms are Android API 24 and iOS 13.0.

### Local development

```bash
flutter pub get
dart run build_runner build
dart format lib test
flutter analyze
flutter test
dart run tool/release_check.dart
flutter run
```

`config/app_config.json` contains the API base URL and HTTP log switch. Client
code and configuration files must not contain TiRTC access keys, secret keys,
device keys, MQTT credentials, or service-side signing secrets.

For authenticated access to the TiRTC Maven repository, set the
`TIRTC_MAVEN_USERNAME` and `TIRTC_MAVEN_PASSWORD` environment variables.
The Android CI job reads GitHub Actions secrets with the same names.

In Android Studio, select the shared `ThingConnect` run configuration.

Release builds use the same bundled configuration and do not require
`--dart-define`. Android signing reads `android/key.properties` when present;
start from `android/key.properties.example` and never commit the real keystore
or passwords. iOS signing remains managed by the Xcode team configuration.

Architecture and milestone requirements are in [`docs/`](docs/).

## 使用与协作

- [使用求助与讨论](https://github.com/tangeai/xiaotai-app/discussions) · [反馈问题或建议](https://github.com/tangeai/xiaotai-app/issues/new/choose) · [安全问题](SECURITY.md)
- [贡献指南](CONTRIBUTING.md) · [双端打包与版本说明](docs/mobile-release.md)
- 本地开发使用 Flutter 3.41.6、JDK 17 和 Node.js 22，iOS 需要 macOS、Xcode 和 CocoaPods。完成上方依赖安装后，用 `flutter devices` 查看设备，再运行 `flutter run -d <设备ID>`。
- [Actions 测试包](https://github.com/tangeai/xiaotai-app/actions/workflows/mobile.yml)中 Android debug APK 仅用于测试，iOS 无签名应用无法直接安装。
