# ThingConnect Flutter M0 工程基础实施记录

> 实施日期：2026-08-20
>
> 对应范围：[架构设计与开发需求清单 18.1 M0](../../thingconnect-flutter-architecture-and-checklist.md#181-m0-工程基础)

## 1. 实施结论

M0 的 FND-001 至 FND-012 已完成。工程当前具备可运行的 Android/iOS App 壳、基础依赖注入、应用配置、主题、网络、登录 Session、路由守卫、日志脱敏、通用状态组件、测试替身和 CI。

真实账号接口、设备接口、TiRTC 初始化与连接不属于 M0，未在本阶段伪造成功结果。

## 2. 工具链与平台基线

| 项目 | 已验证值 |
|---|---|
| Flutter | 3.41.6 stable |
| Dart | 3.11.4 |
| Android Application ID | `com.tangeai.thingconnect` |
| Android 最低版本 | API 24 |
| iOS Bundle ID | `com.tangeai.thingconnect` |
| iOS 最低版本 | 13.0 |
| TiRTC Flutter | 2.3.1 |

TiRTC SDK 自身最低支持 Android API 21，但 Flutter 3.41 的工具链最低版本为 API 24，并会自动迁移更低配置。因此本 App 采用 API 24；原架构清单已同步修正。若产品必须覆盖 Android 5/6，需要单独评估并冻结旧版 Flutter 工具链，不能只修改 Gradle 数字。

## 3. FND 完成映射

| ID | 状态 | 实施结果 |
|---|---|---|
| FND-001 | 完成 | 创建 Android/iOS 工程，应用名 ThingConnect，双端构建通过 |
| FND-002 | 完成 | 引入 Riverpod、go_router、Dio、安全存储、JSON、权限、文件选择、TiRTC 和测试依赖，锁文件已生成 |
| FND-003 | 完成 | 建立 `app/core/features` 的 feature-first 骨架与 Provider 依赖 |
| FND-004 | 完成 | 从 `config/app_config.json` 读取单一 Base URL 与 HTTP 日志开关，配置无效时显示可读错误页 |
| FND-005 | 完成 | 实现对齐 Web 端的 Material 3 主题、品牌标识、认证卡片骨架，以及 Async、Error、Empty、Confirm、Snackbar 组件 |
| FND-006 | 完成 | 实现 ApiClient、ApiEnvelope、AppFailure、ServiceKind，保留 HTTP/业务码/服务来源/requestId |
| FND-007 | 完成 | 实现 Bearer 注入，HTTP 401 与业务 401 均通知 Session，相同 Token 并发通知去重 |
| FND-008 | 完成 | Token/User ID 使用 Secure Storage，退出与鉴权失效统一清理 |
| FND-009 | 完成 | 实现 unknown/authenticated/unauthenticated 路由守卫，无登录页闪烁 |
| FND-010 | 完成 | 实现递归日志脱敏，覆盖 Token、Bearer、JWT、密码、验证码和密钥字段 |
| FND-011 | 完成 | 建立 InMemorySessionStore、MockAuthRepository、StubHttpClientAdapter 和 FakeRtcSession |
| FND-012 | 完成 | 配置 format、build_runner、analyze、test、Android/iOS build CI |

## 4. 平台兼容处理

- `permission_handler` 固定在 12.x，避免 Android 14.x 实现要求 compileSdk 37；iOS 只开启麦克风权限宏。
- `flutter_secure_storage` 固定在 10.x，保持当前 Android SDK 36 工具链可构建。
- `file_picker` 固定在 10.3.10，以支持 iOS 13；iOS 关闭可选媒体和音频 picker，只保留知识库所需的文档文件选择。
- Android 使用 TiRTC 官方 HTTPS Maven 仓库；iOS `Podfile.lock` 已锁定 `TiRTC 2.3.1`。
- 客户端没有 AccessKey、SecretKey、device key、MQTT 凭据或 Token 签名实现。

## 5. 验证结果

| 门禁 | 结果 | 证据 |
|---|---|---|
| DOCS_READY | 通过 | 官方文档缓存经服务端 304 确认，docset `sha256:862b33204f0e37ee56f95fd416cc4d788b2e4e968751fee223d13ac562c72e91` |
| INTEGRATED | 通过 | 依赖、平台配置、基础代码、测试与 CI 已落盘 |
| FORMAT | 通过 | `dart format --output=none --set-exit-if-changed lib test integration_test` |
| ANALYZE | 通过 | `flutter analyze` 无问题 |
| TEST | 通过 | `flutter test` 全部通过 |
| ANDROID BUILT | 通过 | `flutter build apk --debug` 生成 `build/app/outputs/flutter-apk/app-debug.apk` |
| IOS BUILT | 通过 | `flutter build ios --debug --no-codesign` 生成 `build/ios/iphoneos/Runner.app` |
| UI SMOKE | 通过 | Android 模拟器完成登录页启动、键盘滚动和无溢出检查；集成冒烟测试通过 |
| INITIALIZED | 未执行 | M1-C 获取真实 `appId` 后执行 `TiRtc.initialize` |
| CONNECTED/MEDIA/TALKBACK | 未执行 | 需要测试账号、在线设备、RTC Token 和 Android/iOS 真机 |

构建产物位于被 Git 忽略的 `build/`，不作为源码提交。

## 6. M1 入口条件

进入 M1-A/M1-B 可直接复用当前 AppConfig、ApiClient、SessionController、Router 和通用 UI。进入 M1-C 前仍需：

1. 测试环境账号与可用的设备列表/RTC Token 接口。
2. 一台在线 ThingConnect 设备。
3. Android 与 iOS 真机及麦克风权限验收。
4. 按 TiRTC 2.3.1 包内 README 实现并验证初始化、连接、媒体和释放顺序。
