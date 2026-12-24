# ThingConnect Flutter M3 稳定性与发布实施记录

> 实施日期：2026-08-21
>
> 对应范围：[架构设计与开发需求清单 18.7 M3](../../thingconnect-flutter-architecture-and-checklist.md#187-m3-稳定性与发布)

## 1. 实施结论

M3 的代码稳定性、自动化测试、单一配置、安全预检、CI 和 Android/iOS 未签名 Debug/Release 构建已完成。工程已达到可交付正式签名和真机验收的候选状态。

本轮未提供 Android keystore、Apple 发布证书、iOS 真机、可用测试账号和在线设备，因此正式签名、真机弱网、连续 20 次进出、实际可听可见和设备端 stream 14 播放仍是发布门禁，未用 Mock 或编译结果代替。

## 2. 本轮稳定性改进

| 范围 | 实施结果 |
|---|---|
| 前后台 | 进入 inactive/hidden/paused/detached 后幂等释放 RTC，恢复前台后自动获取新 Token 并重建会话 |
| 重复事件 | 合并连续 pause/resume，避免重复释放、重复连接和迟到回调污染 |
| 弱网 | 保留 18 秒连接超时、最多一次自动重试和手动重试，无无限 loading |
| 安全日志 | 新增 AccessKey/SecretKey/MQTT/服务密钥的 Map 和文本脱敏；启动只记录安全配置摘要 |
| 配置安全 | API Base URL 禁止携带用户信息、Query 和 Fragment；Debug/Release 均读取包内 JSON |
| 适配 | 修复 320 px 紧凑屏大字体下品牌栏溢出；退出按钮补齐明确读屏语义 |
| 发布签名 | Android 使用可选 `key.properties` Release 签名，移除 Debug 证书代签；iOS 保留 Xcode Team 签名 |

## 3. QA/REL 清单状态

| ID | 状态 | 证据与边界 |
|---|---|---|
| QA-001 | 完成 | format、analyze、63 项单测/Widget 测试通过 |
| QA-002 | 编译完成，签名待凭据 | Android Debug 和 Release APK 构建通过；Release 未使用 Debug 证书，当前产物未签名 |
| QA-003 | no-codesign 完成，签名待凭据 | iOS device Debug/Release `--no-codesign` 通过；Archive/Validate App 待 Apple 凭据 |
| QA-004 | 自动化完成，真实闭环待联调 | Android 模拟器安装执行登录 -> 绑定 -> 列表 -> 实时 -> 对讲控制流程，使用可控替身 |
| QA-005 | 自动化完成，真机弱网待执行 | 超时、单次重试、前后台、重复事件、迟到回调和幂等释放已测 |
| QA-006 | 完成 | 发布预检、源码脱敏测试、产物配置核对和 JWT 特征扫描通过 |
| QA-007 | 自动化完成，真机抽查待执行 | 320x568 + 1.4 倍字体、1024x768 平板 + 1.3 倍字体、844x390 横屏实时页和关键语义通过 |
| QA-008 | 完成 | 本报告和发布检查表记录负责条件、复现方式和阻断项 |
| REL-001 | 完成 | 单一 JSON 资产，CI 无 `dart-define`，两端 Release 包内配置已核对 |
| REL-002 | 完成 | App/Flutter/Dart/TiRTC/服务地址/平台版本固化在预检和发布检查表 |

## 4. 实际验证结果

| 验证项 | 结果 |
|---|---|
| TiRTC 官方文档 | 本轮在线更新通过，`docset_version=sha256:8f887820701630d158ceb39bf8894260c79fab8c2d6c38dece90594168202157` |
| `dart format --set-exit-if-changed` | 77 个 Dart 文件通过 |
| `flutter analyze` | 无问题 |
| `flutter test` | 63 项通过 |
| Android 核心流程集成测试 | 模拟器安装并执行通过 |
| Android Debug | `build/app/outputs/flutter-apk/app-debug.apk` |
| Android Release | `build/app/outputs/flutter-apk/app-release.apk`，78.5 MB，未签名 |
| Android 包元数据 | `1.0.0(1)`、minSdk 24、targetSdk 36、INTERNET + RECORD_AUDIO |
| iOS Debug no-codesign | `build/ios/iphoneos/Runner.app` |
| iOS Release no-codesign | `build/ios/iphoneos/Runner.app`，48.6 MB |
| iOS 包元数据 | `1.0.0(1)`、MinimumOSVersion 13.0、中文麦克风权限文案 |
| 包内配置 | Android/iOS 均为 `https://xiaotai.chat` + `httpLogEnabled=true` |
| 发布预检 | 通过，无客户端密钥配置和完整 JWT 特征 |

## 5. 待完成的外部门禁

1. Android 负责人提供正式 keystore，执行 AAB 签名、证书指纹和升级安装验证。
2. iOS 负责人提供 Team/Provisioning Profile，执行 Archive 和 Validate App。
3. 测试负责人准备 Android/iOS 真机、测试账号和在线设备，按 [发布检查表](../../release-checklist.md) 执行真实媒体、弱网、前后台和 20 次进出。
4. 只有设备端实际播放 stream 14 后，才能将 `TALKBACK` 标记为通过。

## 6. 已知限制

- M2-A 智能体与 AI 资源按当前决策暂不开发，页面入口已隐藏。
- iOS TiRTC framework 不包含 Simulator slice，iOS 媒体验收必须使用真机。
- HTTP 日志开关当前为开启，但实现只记录 method/path/status/type，不记录 Header、Query 和 Body。
- TiRTC SDK README 最小示例与官方 API 文档的 attach/connect 顺序文字仍存在差异；当前代码保持已验证的“回调 -> attach -> connect -> connected 后 subscribe”顺序。
