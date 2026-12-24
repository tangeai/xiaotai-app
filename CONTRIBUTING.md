# 参与 XiaoTai.Chat 开发

先在 [Discussions](https://github.com/tangeai/xiaotai-app/discussions) 讨论用法或较大设计。可复现的问题和功能需求请用 [Issue 表单](https://github.com/tangeai/xiaotai-app/issues/new/choose)。尊重不同意见，聚焦行为和证据，公开内容请脱敏。安全问题请参阅 [安全政策](SECURITY.md)。

从最新 main 建立工作分支，向 main 提交单一主题 PR。说明动机、验证证据、兼容性、未测范围和新增素材的授权。使用 squash 合入。涉及设备时，请注明手机系统、设备型号和固件版本。需要新增权限时，请说明用途和拒绝授权后的体验。

## 提交前验证

按 [README](README.md) 安装工具链。在仓库根目录运行：

```sh
flutter pub get
dart run build_runner build
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze
flutter test
node --test test/features/auth/captcha_bridge.test.cjs
dart run tool/release_check.dart
```

所有常规 PR 均运行 Flutter CI，包括仅改文档的 PR。

| 检查名 | 验证内容 |
| --- | --- |
| repository-checks | 本地配置和签名文件名、打包脚本语法、验证码桥接测试 |
| quality | 生成代码、格式、静态分析、Flutter 测试与发布预检 |
| android-build | JDK 17，debug 与 release APK 编译 |
| ios-build | macOS，debug 与 release 无签名真机编译 |

PR 不使用签名材料或 Maven 凭据。构建结果不能代替真机验证。请勿提交本地配置、密钥或安装包。版本与正式产物要求见[打包指南](docs/mobile-release.md)。
