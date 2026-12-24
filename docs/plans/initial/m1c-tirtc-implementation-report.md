# ThingConnect Flutter M1-C TiRTC 实时模块实施记录

> 实施日期：2026-08-20
>
> 稳定性修正与模拟器复验：2026-08-21
>
> 对应范围：[架构设计与开发需求清单 18.4 M1-C](../../thingconnect-flutter-architecture-and-checklist.md#184-m1-c-tirtc-实时模块)

## 1. 实施结论

M1-C 的 Flutter 代码、自动化测试和 Android/iOS 构建已完成。设备卡片“实时”入口已接入沉浸式实时页，包含 Token 获取、TiRTC 初始化、远端视频与音频、静音、按住说话、麦克风权限、一次自动重试、手动重试、后台释放、占线提示和无 Token 的诊断时间线。

当前代码与构建证据等级为 `DOCS_READY`、`INTEGRATED`、`BUILT`。Android 模拟器已使用现有测试账号和在线设备完成真实链路复验，达到 `INITIALIZED`、`CONNECTED`、`MEDIA_PLAYING`：SDK 使用默认传输入口 `https://ep-tirtc.tange365.com`，音视频首包和首帧成功，视频以 1280×720、约 15 fps 持续渲染。该结果只作为 Android 模拟器证据，真机权限、对讲和连续 20 次稳定性测试仍待执行。

## 2. 本轮依据

- 当前 TiRTC 中文官方文档缓存检查通过，版本摘要为 `sha256:8f887820701630d158ceb39bf8894260c79fab8c2d6c38dece90594168202157`。
- Flutter 依赖及实际公共源码：`tirtc_flutter 2.3.1`。
- 参考工程：`<local-project-path>`。
- SDK README 的最小示例与最新 API 注释在 attach/connect 顺序上存在差异；本实现采用最新官方指南、SDK 公共 API 注释和参考工程一致的“注册回调 -> attach 输出 -> connect -> connected 后 subscribe”顺序。

## 3. 实现映射

| 范围 | 实施结果 |
|---|---|
| Runtime | 合并相同 appId 的并发初始化；失败后允许重试；生产播放使用 SDK 默认 endpoint，不使用 Token 响应中的管理 API 地址 |
| Session | 独占 Conn、AudioOutput、VideoOutput、AudioInput；迟到回调由 generation 和回调清理隔离 |
| 下行媒体 | stream 10 音频、stream 11 视频；`playing` 和 `rendering` 分别作为真实媒体状态 |
| 静音 | 使用 Flutter SDK 2.3.1 的 `setVolume(0/100)`，不影响视频订阅 |
| 对讲 | stream 14，G.711A、8 kHz、mono、AEC；按下 start，松开/取消/后台 stop |
| 权限 | 首次拒绝可重试，永久拒绝提供系统设置入口；权限等待期间松手不会误启动输入 |
| 重试 | 18 秒连接超时，自动重试最多一次，之后只允许用户手动重试 |
| 生命周期 | inactive/hidden/paused/detached 时幂等释放会话，resumed 后自动获取新 Token 并重建会话；重复事件合并处理 |
| 诊断 | 仅记录设备 ID、阶段、耗时和错误码，不记录 RTC Token |
| UI | 深色沉浸式视频区、连接状态、占线提示、诊断面板、声音和按住说话控制 |

## 4. RTC 清单状态

| ID | 状态 | 说明 |
|---|---|---|
| RTC-001 至 RTC-003 | 完成 | SDK 2.3.1、Android Maven、iOS 13 与两端构建均已验证 |
| RTC-004 | 代码完成，真机待验 | Manifest、Info.plist、iOS permission 宏和设置跳转已实现 |
| RTC-005 至 RTC-018 | 完成 | 核心接口、媒体流程、权限、重试、释放、诊断和 Fake 测试已实现 |
| RTC-019 | 模拟器完成，真机待验 | Android 模拟器已使用真实 Token 达到 INITIALIZED、CONNECTED、MEDIA_PLAYING；设备端对讲播放仍需真机验收 |
| RTC-020 | 待真机 | 需在 Android/iOS 各执行连续进出实时页 20 次稳定性测试 |

## 5. 验证结果

| 验证项 | 结果 |
|---|---|
| `dart format` | 通过 |
| `flutter analyze` | 无问题 |
| `flutter test` | 45 项通过 |
| Android Debug | 生成 `build/app/outputs/flutter-apk/app-debug.apk` |
| iOS Debug device no-codesign | 生成 `build/ios/iphoneos/Runner.app` |
| Android 模拟器启动 | 登录会话、设备列表和实时页正常；TiRTC initialize=0，endpoint mode 为 default |
| Android 模拟器连接 | 默认入口解析为 `https://ep-tirtc.tange365.com`，连接状态 error=0，页面显示“已连接” |
| Android 模拟器媒体 | 音视频 `first_packet=1`、`first_output=1`；H.264 软件解码 1280×720、约 15 fps，持续渲染错误为 0 |

iOS TiRTC framework 当前不包含 Simulator slice，因此 iOS 验证使用 device target；这不影响真机包，但不能把 iOS 模拟器构建作为验收方式。

## 6. 真机验收项

1. Android 与 iOS 首次对讲均出现麦克风权限弹窗，拒绝和永久拒绝状态正确。
2. 真实设备连接依次达到 INITIALIZED、CONNECTED、音频 playing、视频 rendering。
3. 按住说话时输入进入 running，设备端从 stream 14 播放 G.711A 8 kHz 音频，松手立即停止。
4. 后台、返回、退出登录后无麦克风占用、旧声音、黑屏对象或迟到回调污染。
5. Android/iOS 各连续进入和退出实时页 20 次，无崩溃和资源残留。
