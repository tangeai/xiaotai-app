# ThingConnect Flutter 发布检查表

> 发布目标：Android API 24+ / iOS 13.0+

## 1. 发布身份

| 项目 | 固定值 |
|---|---|
| App 版本 | `1.0.0+8` |
| Android applicationId | `chat.xiaotai.app` |
| iOS Bundle ID | `chat.xiaotai.app` |
| iOS 桌面显示名 | 探鸽小钛 |
| Flutter | `3.41.6` |
| Dart | `3.11.4` |
| TiRTC Flutter SDK | `2.5.0` |
| TiRTC Android native SDK | `2.5.0` |
| TiRTC iOS native SDK | `2.5.0` |
| TiRTC 官方文档 | `sha256:add27fd3b5b3734cc8e8273cb18d481b41f174cc3c6635fc500f459f83649601`（2026-09-23 在线复核） |
| App 配置 | `config/app_config.json` |
| API Base URL | `https://xiaotai.chat` |
| HTTP 元数据日志 | 开启，不记录 Header、Query 和 Body |

## 2. 自动化门禁

发布前在工程根目录执行：

```bash
flutter pub get
dart run build_runner build
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze
flutter test
dart run tool/release_check.dart
(cd android && ./gradlew app:dependencyInsight --configuration releaseRuntimeClasspath --dependency com.tange.ai:tirtc > ../build/android-tirtc-dependency.txt)
dart run tool/release_check.dart --android-dependency-report build/android-tirtc-dependency.txt
flutter build apk --debug
flutter build apk --release
flutter build ios --debug --no-codesign
flutter build ios --release --no-codesign
```

Android 模拟器可额外执行：

```bash
flutter test integration_test/core_flow_test.dart
```

全部命令通过后，只能证明代码、平台工程、未签名产物和可控替身流程通过，不能代替真实设备媒体验收。

## 3. 配置与安全

- Debug 和 Release 都读取包内同一份 `config/app_config.json`，不传入 `dart-define` 环境参数。
- 发布预检必须输出 App 版本、TiRTC 版本、API 地址和 HTTP 日志开关。
- App 配置只允许无用户信息、Query 和 Fragment 的 HTTPS Base URL。
- 源码、配置和安装包不得包含 AccessKey、SecretKey、device key、MQTT 密码、完整 JWT 或私钥。
- 日志只记录路径、状态码、阶段、耗时和 TiRTC 错误码；所有 Token、验证码、密码和密钥字段必须脱敏。

## 4. Android 签名发布

1. 从 `android/key.properties.example` 创建本地 `android/key.properties`，填入正式 keystore 信息。
2. keystore、`key.properties` 和密码不得提交到 Git，由发布负责人或 CI Secret 管理。
3. 执行 `flutter build appbundle --release`，确认 Gradle 使用 `release` 签名而不是 Debug 证书。
4. 核对 `versionCode`、`versionName`、API 24、麦克风与扫码相机权限和目标 ABI。
5. 首次分发验证新包独立安装、与旧包并存及重新登录。后续仅对同包名、同签名的版本验证覆盖升级。
6. 按[蒲公英分发说明](mobile-release.md)核对新应用目标和正式签名指纹。核实外部渠道版本未占用，先发布同提交的正式 GitHub Release，再手动分发一次，不使用旧版直传脚本。

未提供 `key.properties` 时，工程只产出未签名 Release 编译候选包，不得直接发布。

## 5. iOS 签名发布

1. 在 `ios/Runner.xcworkspace` 配置正式 Team、Bundle ID 和 Provisioning Profile。
2. 核对版本号与构建号是否匹配上表，检查 iOS 13.0 部署目标及麦克风、扫码相机用途文案。
3. 使用 Generic iOS Device 执行 Archive，完成 Validate App。
4. 在真机上验证首次安装、覆盖升级、麦克风授权和后台返回。

`--no-codesign` 构建通过不代表 Apple 正式签名和 Archive 已通过。

## 6. 真实环境验收

| 场景 | Android | iOS | 必要证据 |
|---|---|---|---|
| 注册/登录/找回密码 | 待执行 | 待执行 | 账号、时间、结果，日志脱敏 |
| 绑定 -> 列表 -> 重命名 | 待执行 | 待执行 | 测试设备 ID、服务端结果 |
| TiRTC CONNECTED | 待真机 | 待真机 | 连接回调与脱敏日志 |
| 音频 playing / 视频 rendering | 待真机 | 待真机 | 实际可听、可见 |
| stream 14 按住说话 | 待真机 | 待真机 | 输入 running，设备端实际播放 |
| 多人对讲建房/入房/退房 | 待测试账号 | 待测试账号 | 脱敏 request-id、两设备同一房间、退出后服务端状态 |
| 多人对讲在线人数 | 待两设备 | 待两设备 | 两设备 joined 时 `online_count=2`，单设备退出后人数更新 |
| 多人对讲默认收听/实体键双向发言 | 待两设备 | 待两设备 | 两端实际可听，分别按住实体键时对端听到；手机无音频参与 |
| 多人对讲离线/忙碌恢复 | 待可控设备 | 待可控设备 | waiting_device/suspended 后由设备与服务端自动回房，App 只刷新展示 |
| 多人对讲房间解散 | 待服务端资格 | 待服务端资格 | 全员退出及 24 小时空房规则符合服务端合同 |
| AI 角色 CRUD/绑定/恢复默认 | 待测试账号 | 待测试账号 | 唯一前缀资源、脱敏 request-id、最终服务端绑定事实与清理结果 |
| 知识库上传/关联/移除/清理 | 待测试账号 | 待测试账号 | 小型非敏感 fixture、上传与全量 document_ids 关联、最终清理 |
| MCP CRUD 与角色选择 | 待测试账号 | 待测试账号 | 无真实秘密的 endpoint、Bearer 不回显/不落日志、最终清理 |
| 设备插件写合同 | 待专用探针 | 待专用探针 | POST/PUT 脱敏 schema；未确认前客户端只读，不宣称 CRUD |
| 音色试听及试听后 TiRTC 回归 | 待真机 | 待真机 | HTTPS sample 可播放且后台/返回停止；随后远端音频和按住说话可用 |
| Wi-Fi/蜂窝切换与断网恢复 | 待执行 | 待执行 | 无无限 loading，可重试恢复 |
| 前后台切换 | 待真机 | 待真机 | 后台释放，前台自动重连 |
| 连续进出实时页 20 次 | 待真机 | 待真机 | 无崩溃、无残留声音或麦克风占用 |
| 大字体、横屏、平板、读屏语义 | 待真机抽查 | 待真机抽查 | 无溢出，关键按钮可识别 |

## 7. 发布阻断条件

- 没有 Android/iOS 正式签名凭据。
- 没有可用测试账号、在线设备或真机。
- 未完成真实 `CONNECTED`、`MEDIA_PLAYING` 和 `TALKBACK` 验收。
- 多人对讲发布声明若包含该能力，则真实 API 主干和两台设备实际音频未通过时阻断；自动化、fake、静态合同或双端构建不能替代。
- AI 角色发布声明若包含完整管理能力，则生产 CRUD/绑定/清理、知识文件真实链路和 Android/iOS 试听后 TiRTC 回归未通过时阻断；设备插件 writer 在合同探针前必须保持关闭。
- 安装包配置与本检查表不一致，或出现未脱敏 Token/密钥。
