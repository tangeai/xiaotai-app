# ThingConnect Flutter App 架构设计与开发需求清单

> 文档版本：V1.0
>
> 编制日期：2026-08-20
>
> 输入文档：[ThingConnect Flutter App 需求文档](./thingconnect-flutter-app-requirements.md)
>
> 目标：给出可直接用于 Flutter 工程初始化、任务拆分、代码评审和验收的务实架构。首期面向 Android/iOS，不做与当前业务规模不匹配的过度设计。
>
> 版本说明：本文中的具体 SDK 版本是编制时设计基线；当前候选身份统一以[发布检查表](./release-checklist.md)为准。

## 1. 架构目标

架构必须支持以下业务主线：

1. 用户登录、注册、找回密码和登录态管理。
2. 设备列表、绑定、命名、重置和配额查询。
3. TiRTC 实时视频、远端音频、静音和按住说话。
4. 设备多人对讲房间的创建、加入、状态查看和退出。
5. 智能体、知识库、MCP 工具和设备插件管理。
6. 设备联系人、VoIP 联系人、申请、审批、备注和删除。

架构质量目标：

- 页面、状态、业务请求和平台 SDK 职责清晰。
- TiRTC 对象生命周期可控，快速进出页面不泄漏连接或麦克风。
- user-server、ai-server、call-server 不同错误语义能够正确保留。
- Token 和密钥边界明确，不进入普通存储和日志。
- M1 核心闭环可先交付，M2 功能可在不重构基础层的前提下增加。
- 单人或小团队可维护，不为了“分层完整”引入重复模型和样板代码。

## 2. 架构原则

### 2.1 采用的原则

- **Feature-first**：代码先按业务模块分组，每个模块内部再分数据和页面。
- **单向依赖**：页面依赖 Controller，Controller 依赖 Repository，Repository 依赖基础设施。
- **状态与 SDK 对象分离**：可渲染状态进入 Riverpod，TiRTC 原生对象只由 Session 持有。
- **服务端是权限真相来源**：客户端只做输入校验，不自行推导设备或资源归属。
- **显式资源释放**：网络请求可取消，RTC 输入/输出/连接必须按顺序释放。
- **渐进交付**：M1 完成账号、设备、实时链路；M2 再完成 AI 和联系人。

### 2.2 明确不采用

| 不采用项 | 原因 |
|---|---|
| 多仓库、Flutter package 微模块拆分 | 当前是单 App，发布和依赖关系不需要独立包治理 |
| 完整 Clean Architecture 的 Entity/DTO/ViewModel 三套模型 | 接口模型规模可控，重复映射成本高于收益 |
| 每个动作单独创建 UseCase 类 | Controller 调用 Repository 已能表达业务流程 |
| `get_it` 等额外 Service Locator | Riverpod 已同时承担状态管理和依赖注入 |
| Retrofit/API Client 代码生成 | 接口数量可控，Dio + Repository 更便于处理不同服务错误语义 |
| Hive/Isar/SQLite 离线数据库 | 当前没有离线业务要求；只保存登录 Token |
| 全局 EventBus | 会隐藏依赖；跨模块变化通过 Provider 失效和 Session 状态处理 |
| 自动重试所有 HTTP 请求 | 写操作可能重复执行，绑定和删除尤其不能盲目重试 |
| 首期证书 Pinning | 会增加证书轮换和发布风险；首期使用标准 HTTPS 和系统信任链 |
| 首期埋点、远程配置、动态主题 | 不属于等价功能闭环，后续按产品需要增加 |

## 3. 技术选型

### 3.1 核心选型

| 领域 | 选型 | 使用范围 |
|---|---|---|
| UI | Flutter Material 3 | 页面、组件、主题和响应式布局 |
| 状态管理/DI | `flutter_riverpod` | Session、列表、页面 Controller 和依赖注入 |
| 路由 | `go_router` | 声明式路由、登录守卫和深链参数 |
| HTTP | `dio` | JSON API、multipart 上传、超时、取消和拦截器 |
| 安全存储 | `flutter_secure_storage` | `user_jwt` 和最小登录会话数据 |
| JSON | `json_annotation` + `json_serializable` | API 模型序列化 |
| 权限 | `permission_handler` | 麦克风权限检查和系统设置跳转 |
| 文件选择 | `file_picker` | 知识库文件上传 |
| 日期格式 | `intl` | 绑定时间、申请时间显示 |
| RTC | `tirtc_flutter`（精确版本见发布检查表） | 连接、音视频播放和语音对讲 |
| 测试 | `flutter_test`、`integration_test`、`mocktail` | 单元、组件和集成测试 |

所有依赖解析结果锁定到 `pubspec.lock`；TiRTC 还由发布预检核对 Flutter 包、Android/iOS native 声明、平台解析结果与当前发布事实。本架构文档不平行维护易过期的当前版本号。

### 3.2 暂不引入的常用包

- 不引入 `freezed`：使用 Dart 不可变类、`json_serializable` 和 Riverpod `AsyncValue` 已足够。
- 不引入 `connectivity_plus`：网络是否真正可用以实际请求结果为准。
- 不引入图片缓存库：当前没有需要缓存的远程业务图片。
- 不引入本地数据库：设备、角色和联系人均以服务端为准。
- 不引入通用日志包：先使用统一封装的 `dart:developer`，并实现敏感字段过滤。

## 4. 总体架构

```mermaid
flowchart TB
    UI["Pages / Widgets"] --> CTL["Riverpod Controllers"]
    CTL --> REP["Repositories"]
    REP --> API["Dio ApiClient"]
    REP --> STORE["Secure SessionStore"]
    CTL --> RTC["RtcSession"]
    RTC --> SDK["tirtc_flutter"]
    API --> USER["user-server"]
    API --> AI["ai-server"]
    API --> CALL["call-server"]
    USER -. "服务端内部" .-> MQTT["MQTT Broker"]
    SDK --> DEVICE["TiRTC 设备端"]
```

Flutter App 不直连 MQTT，不调用设备注册接口，不签发 TiRTC Token。App 的两条外部链路为：

- 业务链路：Flutter -> HTTPS API -> user/ai/call server。
- 实时链路：Flutter -> TiRTC Flutter SDK -> 设备端。

## 5. 依赖规则

### 5.1 允许的依赖

```text
presentation -> controller -> repository -> core/network|storage
presentation -> core/ui
live controller -> device repository + core/rtc
repository -> feature models + core/network
app -> all feature route entries
```

### 5.2 禁止的依赖

- Widget 不直接调用 Dio、Secure Storage 或 TiRTC SDK。
- Repository 不引用 Widget、BuildContext、Router 或 Snackbar。
- `core` 不反向依赖任何 `features` 目录。
- Feature 之间不直接读取对方页面 Controller；共享数据通过 Repository Provider 或只读 Provider 暴露。
- API Model 不持有 TextEditingController、FocusNode、TiRtcConn 等运行时对象。
- 网络拦截器不直接导航；它只通知 SessionController 登录态已失效。

## 6. 工程目录

```text
lib/
├── main.dart
├── bootstrap.dart
├── app/
│   ├── app.dart
│   ├── app_router.dart
│   ├── app_theme.dart
│   └── app_config.dart
├── core/
│   ├── network/
│   │   ├── api_client.dart
│   │   ├── api_envelope.dart
│   │   ├── api_failure.dart
│   │   ├── auth_interceptor.dart
│   │   └── service_kind.dart
│   ├── storage/
│   │   └── session_store.dart
│   ├── logging/
│   │   └── app_logger.dart
│   ├── rtc/
│   │   ├── media_contract.dart
│   │   ├── rtc_runtime.dart
│   │   ├── rtc_session.dart
│   │   ├── rtc_session_state.dart
│   │   └── tirtc_session.dart
│   └── ui/
│       ├── app_async_view.dart
│       ├── app_error_view.dart
│       ├── app_empty_view.dart
│       ├── app_confirm_dialog.dart
│       └── app_snackbar.dart
├── features/
│   ├── auth/
│   │   ├── auth_models.dart
│   │   ├── auth_repository.dart
│   │   ├── session_controller.dart
│   │   ├── captcha_gateway.dart
│   │   ├── login_page.dart
│   │   ├── register_page.dart
│   │   └── reset_password_page.dart
│   ├── devices/
│   │   ├── device_models.dart
│   │   ├── device_repository.dart
│   │   ├── device_list_controller.dart
│   │   ├── device_list_page.dart
│   │   ├── bind_device_controller.dart
│   │   └── bind_device_page.dart
│   ├── live/
│   │   ├── live_controller.dart
│   │   ├── live_state.dart
│   │   └── live_page.dart
│   ├── group_talk/
│   │   ├── group_talk_models.dart
│   │   ├── group_talk_repository.dart
│   │   ├── group_talk_controller.dart
│   │   └── group_talk_page.dart
│   ├── agents/
│   │   ├── agent_models.dart
│   │   ├── agent_repository.dart
│   │   ├── ai_resource_models.dart
│   │   ├── ai_resource_repository.dart
│   │   ├── agent_controllers.dart
│   │   ├── ai_resource_controllers.dart
│   │   ├── agent_workspace_page.dart
│   │   ├── agent_editor_page.dart
│   │   ├── agent_form_components.dart
│   │   ├── voice_preview_player.dart
│   │   ├── knowledge_page.dart
│   │   ├── mcp_tools_page.dart
│   │   └── device_plugins_page.dart
│   └── contacts/
│       ├── contact_models.dart
│       ├── contact_repository.dart
│       ├── contact_controller.dart
│       └── contact_page.dart
└── shared/
    └── widgets/
        ├── device_status_badge.dart
        └── form_submit_button.dart

test/
├── core/
├── features/
├── fixtures/
└── helpers/

integration_test/
├── auth_device_flow_test.dart
└── live_session_smoke_test.dart
```

目录保持扁平。单个 Feature 文件明显超过约 300 行或存在可独立测试的复杂组件时再拆子目录，不提前建立空的 `domain/data/presentation` 三层目录。

## 7. 应用启动与配置

### 7.1 启动顺序

1. `WidgetsFlutterBinding.ensureInitialized()`。
2. 从打包 Asset `config/app_config.json` 读取 `AppConfig`。
3. 初始化日志和安全存储。
4. 创建 Riverpod `ProviderScope`。
5. SessionController 读取本地 Token。
6. Router 根据 `unknown/authenticated/unauthenticated` 决定启动页。
7. TiRTC 不在无 `app_id` 时提前初始化；进入实时页并取得 RTC Token 后再初始化。

### 7.2 应用配置

```json
{
  "apiBaseUrl": "https://xiaotai.chat",
  "httpLogEnabled": true
}
```

约束：

- App 只配置当前 Web 服务使用的统一域名。
- `config/app_config.json` 随应用打包，只保存 API 地址和 HTTP 日志开关。
- App 内不包含 TiRTC AccessKey、SecretKey、device_key、MQTT 密码或内部服务 Key。
- 真实出现第二套服务或不同签名需求后，再评估 productFlavor 和 iOS Scheme。

## 8. Session 与路由设计

### 8.1 Session 状态

```text
unknown -> authenticated
unknown -> unauthenticated
authenticated -> unauthenticated  // logout 或服务端 401
```

`SessionController` 是 App 生命周期 Provider，职责只有：

- 读取和保存 `user_jwt`、`user_id`。
- 登录/注册成功后切换为 authenticated。
- 收到鉴权失效通知后只处理一次退出，避免并发 401 重复跳转。
- 退出时清安全存储并使设备、角色、联系人缓存失效。

### 8.2 路由守卫

| Session | 访问登录页 | 访问业务页 |
|---|---|---|
| unknown | 显示启动页 | 显示启动页 |
| unauthenticated | 允许 | 重定向 `/auth/login` |
| authenticated | 重定向 `/devices` | 允许 |

忘记密码页允许在已登录状态下显式访问，但重置成功后必须退出旧 Session。

路由只传 `deviceId/agentId/contactId` 等稳定 ID。可把列表对象作为 `extra` 优化首屏显示，但详情页仍必须能仅凭 ID 正常加载。

## 9. 网络层设计

### 9.1 ApiClient

一个 Dio 实例服务所有同源接口，配置：

- Base URL 来自 `AppConfig`。
- 连接超时 10 秒，普通响应超时 20 秒。
- JSON 请求默认 `Content-Type: application/json`。
- AuthInterceptor 从 SessionStore 读取 Token 并添加 Bearer Header。
- 上传接口使用 FormData 和独立较长超时。
- 页面销毁时用 `CancelToken` 取消仍未完成的非关键请求。

### 9.2 响应 Envelope

统一解析以下外层结构，但不丢弃 HTTP 状态和业务服务来源：

```text
ApiEnvelope<T>
├── code
├── msg
├── data
├── httpStatus
├── requestId
└── serviceKind: user | ai | call
```

`code == 200` 才是当前 App 调用接口的成功。call-server 业务错误可能仍是 HTTP 200，Repository 必须检查业务 code。

### 9.3 Failure 模型

```text
AppFailure
├── network       // 无网络、DNS、TLS、连接中断
├── timeout       // 连接或响应超时
├── unauthorized  // HTTP/code 401
├── validation    // 参数或验证码错误
├── forbidden     // 资源归属或安全错误
├── business      // 设备离线、配额、联系人状态等
├── server        // 5xx、AI 上游 50200
├── parsing       // 响应结构不符合契约
└── cancelled     // 页面离开主动取消
```

Failure 保留：`httpStatus`、`businessCode`、`serviceKind`、安全可展示的 `message`、`requestId`。UI 根据 Feature 语境映射文案，不在 ApiClient 中建立跨服务全局业务码文案表。

### 9.4 重试策略

| 操作 | 策略 |
|---|---|
| GET 列表/详情 | 页面提供手动重试；网络瞬断可由用户下拉刷新 |
| 登录/注册/发码 | 不自动重试 |
| 绑定设备 | 不自动重试 |
| 创建/修改/删除资源 | 不自动重试 |
| 文件上传 | 失败后用户手动重新上传 |
| RTC 连接 | Controller 最多自动重试 1 次，之后显示手动重试 |

## 10. 数据模型与状态管理

### 10.1 模型策略

- 每类 API 使用一个不可变 Dart 模型，字段按服务端 JSON 保留。
- 请求模型和响应模型结构明显不同时分开定义。
- 不额外复制一套 Domain Entity。
- 日期在 Model 中保留 `DateTime?`，格式化放在 UI formatter。
- AI `service_config.config` 结构动态，使用明确的已知子模型和受控 `Map<String, Object?>`，不在 UI 中直接拼原始 JSON。
- 取消知识库关联时必须支持把 `ali_rag` 显式序列化为 `null`。

### 10.2 状态生命周期

| 状态 | 生命周期 | 实现建议 |
|---|---|---|
| Session | App 级 | 常驻 Provider |
| 设备列表 | 登录会话级、短缓存 | Async Provider/Controller，变更后 invalidate |
| 表单输入 | 页面级 | Flutter Form + TextEditingController |
| 角色/资源列表 | 页面或会话级短缓存 | AutoDispose Provider，需要时 keepAlive 短时复用 |
| 联系人 | 按 deviceId 页面级 | Provider family |
| 多人对讲房间 | 按 deviceId 页面级 | AutoDispose Provider family；设备卡只保存摘要视图状态 |
| RTC Session | 实时页面级 | AutoDispose Controller + 显式 dispose |
| 上传进度 | 当前上传任务级 | 页面 Controller |

不要把每个输入框都建成全局 Provider。只有跨组件共享、异步加载或需要测试的业务状态进入 Controller。

## 11. TiRTC 架构设计

### 11.1 组件职责

| 组件 | 生命周期 | 职责 |
|---|---|---|
| `RtcRuntime` | App 级 | 根据 `appId` 幂等执行 `TiRtc.initialize`，合并并发初始化；当前生产播放使用 SDK 默认 endpoint |
| `RtcSession` | 页面级接口 | start、mute、talkback、stop、dispose |
| `TiRtcSession` | 页面级实现 | 持有 Conn、AudioOutput、VideoOutput、AudioInput |
| `LiveController` | 页面级 | 获取 Token、驱动 Session、输出 UI 状态 |
| `LiveState` | 页面级纯数据 | phase、连接/媒体状态、静音、对讲、错误码 |

`TiRtcConn`、`TiRtcAudioOutput`、`TiRtcVideoOutput`、`TiRtcAudioInput` 不进入 Riverpod State，也不跨页面复用。

### 11.2 媒体常量

```dart
abstract final class MediaContract {
  static const remoteAudioStreamId = 10;
  static const remoteVideoStreamId = 11;
  static const talkbackStreamId = 14;
}
```

对讲固定使用 G.711A、8 kHz、单声道、AEC 开启。更改采样率必须和设备端同步联调。

### 11.3 连接流程

```mermaid
stateDiagram-v2
    [*] --> fetchingToken
    fetchingToken --> initializing
    initializing --> connecting
    connecting --> connected
    connected --> mediaBuffering
    mediaBuffering --> mediaPlaying
    connecting --> failed
    mediaBuffering --> failed
    mediaPlaying --> reconnecting
    reconnecting --> connected
    reconnecting --> failed
    failed --> fetchingToken: retry
    connected --> disposing
    mediaPlaying --> disposing
    disposing --> disposed
```

具体顺序：

1. DeviceRepository 请求 `/v1/user/device/rtc-token`。
2. `RtcRuntime.ensureInitialized(appId)`；endpoint 保持 SDK 默认值，并使用同一个 in-flight Future 避免重复初始化。
3. 创建 Conn、AudioOutput、VideoOutput、AudioInput，先注册所有回调。
4. AudioOutput attach stream 10，VideoOutput attach stream 11。
5. 页面挂载 `videoOutput.view()`。
6. 调用 `connect(remoteId: deviceId, token: token)`。
7. 只有连接状态进入 `connected` 后订阅 stream 10/11。
8. AudioOutput 进入 `playing` 才算出声；VideoOutput 进入 `rendering` 才算首帧。

`connect()` 同步返回 0 只表示请求已提交，不能把页面直接切换为“已连接”。

### 11.4 对讲流程

- 首次按下前检查麦克风权限。
- 权限允许后，AudioInput 在当前 Session 内配置和 attach 一次。
- 每次按下调用 `start()`，每次松开、滑出、手势取消或页面失焦调用 `stop()`。
- 连续按下期间防止重复 start。
- 页面销毁时再执行 stop、detach、dispose。
- App 进入后台或音频焦点中断时立即停止对讲。
- 永久拒绝权限时只提供系统设置引导，不循环弹窗。

### 11.5 静音

- 静音只控制本地 AudioOutput，不取消视频订阅。
- Flutter SDK 已公开 `AudioOutput.setVolume(0/100)`，使用音量接口实现静音/恢复，避免反复 detach/attach；当前候选版本见发布检查表。
- 调整声音前确认 Session 仍为 connected；调用失败进入可提示错误，不影响视频显示。

### 11.6 释放流程

统一由 `RtcSession.dispose()` 幂等执行：

1. 标记 disposing，阻止新的 start/talkback。
2. AudioInput stop。
3. AudioInput detach、dispose。
4. 取消视频 stream 11 和音频 stream 10 订阅。
5. VideoOutput/AudioOutput detach、dispose。
6. Conn disconnect、dispose。
7. 清除回调引用并进入 disposed。

页面返回、路由替换、退出登录、App 进入后台都必须触发该流程。迟到回调通过 Session generation 或 disposed 标志丢弃，不能更新新页面状态。

### 11.7 App 生命周期策略

首期采用稳定优先策略：

- `inactive/paused`：停止对讲并释放 RTC Session。
- `resumed`：页面显示“连接已暂停”，由用户点击重新连接；不在后台自动反复重连。
- 同一时间只允许一个实时监控页面存在。
- `in_call=true` 显示非阻塞提示，仍允许按需求尝试连接。
- Token 接口的 `endpoint` 仅保留用于响应兼容，不直接传给 TiRTC SDK；当前生产播放统一使用 SDK 默认 endpoint，避免把管理 API 地址误作实时传输入口。

## 12. Feature 设计

### 12.1 Auth

`AuthRepository` 负责 captcha 配置、发码、登录、注册和重置密码。`SessionController` 只管理会话，不承载表单字段。

`CaptchaGateway` 定义：

```text
verify(captchaId) -> CaptchaTicket(captchaId, validate, user)
```

- `captcha_id` 为空时返回无需验证结果。
- 生产实现通过易盾 Flutter SDK、平台桥接或受控 WebView 完成，具体方案是开发前门禁。
- 页面只依赖 Gateway，不直接依赖供应商 SDK。

### 12.2 Devices

`DeviceRepository` 负责 quota、list、bind、bindById、rename、reset 和 rtcToken。

`DeviceListController` 负责：

- 首次加载和下拉刷新。
- 正确区分 loading、empty、error 和 data。
- 命名/重置成功后使列表和 quota 失效。
- 进入绑定页前查询 quota。

`BindDeviceController` 负责两种绑定提交和业务码文案。验证码输入限制为 6 位数字；设备 ID 只做基础格式校验。

### 12.3 Live

`LiveController` 依赖 DeviceRepository、RtcRuntime、RtcSessionFactory 和 PermissionGateway。

页面只消费 LiveState 并调用以下意图：

```text
connect()
retry()
toggleMute()
startTalkback()
stopTalkback()
onAppLifecycleChanged()
dispose()
```

视频 Widget 由 RtcSession 提供，但不放进 LiveState。Controller 必须能注入 FakeRtcSession 进行单元测试。

### 12.4 Group Talk

`GroupTalkRepository` 只负责现有 call-server `/v1/call/group/web/device/:deviceId` 的 GET/create/join/leave 合同；路径段编码，create/join/leave body 不进入日志。`GroupTalkController(deviceId)` 先通过 `DeviceRepository` 确认设备归属，再管理首次快照、输入边界、写操作 busy gate、命令返回快照、一次 GET 校验、迟到响应与冻结 assignment 退房。

`DeviceListController` 在设备主列表可渲染后用最多 4 个 worker 获取摘要；单卡失败写入对应摘要状态，generation 与每设备 request id 防止旧结果串卡。页面和卡片共享 Repository/model，不互读对方 Controller；没有 timer、轮询、MQTT 或本地房间持久化。

### 12.5 Agents

为避免单个 Repository 过大，拆为两个：

| Repository | 职责 |
|---|---|
| `AgentRepository` | 角色 CRUD、默认角色、音色、设备角色绑定 |
| `AiResourceRepository` | 知识库、文件、MCP 工具、设备插件 |

页面状态：

- 角色列表和当前设备绑定并行加载。
- 编辑使用显式 Draft，不边输入边请求。
- 保存成功后刷新角色列表和设备绑定状态。
- 删除当前绑定角色后同步解除本地展示绑定。
- AI 上游 `50200` 时保留 Draft，不清空表单。
- MCP Bearer Token 不进入 State、日志和错误对象；服务端不回显旧 token 时，编辑必须重新输入，不能猜测“省略即保留”。
- MCP 应用级列表的所有权不在 summary 中乐观推断；详情缺少非空 `app_id` 时 fail closed 为只读。
- `is_default=true` 的平台知识库在 UI 和 Controller 双层禁止索引及文档关联 mutation；文件 DELETE 只接受本人文件清单已经证明所有权的 ID。
- 文件上传使用 Dio onSendProgress 和 CancelToken；上传、详情读取和全量关联 PUT 共用 operation 取消边界，本人文件列表支持跨页面恢复孤立上传。
- `40000/40300/40400/42900/50200` 以结构化业务码保留到页面状态：配额锁住创建入口，越权/失效详情返回刷新，失败表单原地保留。
- 设备插件仅宽容读取列表/详情并供角色选择；POST/PUT writer 在认证探针确认参数合同前停线。

### 12.6 Contacts

`ContactRepository` 负责 contacts、pending、request、respond、remark、delete。

`ContactController(deviceId)` 负责：

- 当前设备联系人列表。
- 用户名下全部待审批列表。
- 切换 deviceId 后只重载联系人。
- 变更成功后刷新联系人和 pending。
- auto/manual/voip 三种类型的操作权限。
- 分区显示部分失败：pending 加载失败不应隐藏已成功加载的联系人。

App 不直连 MQTT。首期提供页面手动刷新；联系人实时通知或轮询属于 M3，不作为 M2 阻塞。

## 13. UI 与设计系统

### 13.1 主题

- 使用 Material 3 `ColorScheme`。
- 视觉参照 Web `/devices` 与 `auth.html`，移动端采用专业、简洁、克制的轻量控制台风格。
- 核心颜色：`ink #172026`、`muted #687279`、`line #DFE4E2`、`background #F9FAFB`、`accent #0F766E`、`success #10B981`、`danger #EF4444`。
- 使用系统字体，不增加网络字体依赖；标题、正文、说明保持 22-24/14-15/12-13 sp 的清晰层级。
- 统一定义 8/12/16/20/24/32 spacing、10/16/20 radius、cardBorder 和 videoOverlay，不散落无语义 magic number。
- 顶栏约 60-64 px，输入框和主要按钮至少 48 px，可点击区域至少 44 x 44 px。
- 阴影仅用于认证卡片、弹窗和浮动按钮；普通列表卡片使用细边框，不堆叠高海拔阴影。
- 实时页使用独立深色 Theme 局部覆盖，不把整个 App 做成深色主题。

### 13.2 通用组件

只抽取重复出现至少两次且行为一致的组件：

- ThingConnect 品牌标识和认证页面骨架。
- Async loading/empty/error 容器。
- 提交按钮和进行中状态。
- 确认删除/重置对话框。
- 设备在线状态和能力标签。
- Snackbar 显示入口。

不建立“大而全”的通用 Form Builder 或配置驱动页面。

### 13.3 响应式

- 手机使用单列和全屏编辑页。
- 宽度大于约 720 px 时设备列表可双列，智能体列表/编辑可双栏。
- 认证卡片最大宽度约 430 px，手机水平边距 20 px，平板保持窄卡片居中而不是拉满。
- 实时视频保持 16:9，横屏优先扩大视频区域。
- 安全区域、键盘遮挡和系统字体放大必须正常。

## 14. 安全与日志

### 14.1 存储

- Secure Storage 只保存 `user_jwt`、`user_id` 和必要会话版本。
- RTC Token 只在 LiveController 内存中存在。
- 密码、验证码、MCP Bearer Token 不持久化。
- 退出登录清理安全存储和所有用户级 Provider 缓存。

### 14.2 日志脱敏

允许记录：

- 接口路径、HTTP 状态、业务 code、request ID、耗时。
- deviceId、RTC state、stream ID、TiRTC 错误码。
- SDK 版本、App 版本、平台版本。

禁止记录：

- Authorization Header、完整 user JWT、RTC Token。
- 密码、邮箱验证码、Captcha validate。
- MCP Bearer Token。
- AccessKey、SecretKey、device_key、MQTT 密码、内部服务 Key。

生产默认关闭 HTTP body 日志。开发日志也必须经过 Header/字段过滤。

## 15. 测试架构

### 15.1 单元测试

| 对象 | 必测内容 |
|---|---|
| ApiClient/Envelope | HTTP 与业务 code 组合、call-server HTTP 200 业务失败、解析失败 |
| SessionController | 启动恢复、登录、并发 401、退出清缓存 |
| DeviceRepository | 全部主要错误码映射 |
| DeviceListController | loading/empty/error/data、变更后刷新 |
| GroupTalkRepository/Controller | path/body/envelope、ASCII 输入边界、写后单次校验、重复提交、冻结 assignment、迟到响应和无轮询 |
| LiveController | Token、初始化、连接、首帧、重试、后台、释放 |
| RtcSession | 调用顺序、幂等 dispose、迟到回调丢弃 |
| AgentRepository | `ali_rag:null`、50200 保留草稿、资源归属错误 |
| ContactRepository | 三类联系人、HTTP 200 业务错误、auto 删除保护 |

### 15.2 Widget 测试

- 登录/注册/重置表单校验和按钮状态。
- 设备列表四种状态。
- 设备卡多人对讲摘要的 loading/success/failure、关系点、四入口响应式布局，以及房间页创建/加入/状态/退出。
- 绑定结果与错误提示。
- 实时页连接、首帧前、播放、失败和权限状态。
- 默认角色只读、角色编辑和资源选择。
- 联系人三个分区和允许操作。

### 15.3 集成与真机测试

- 使用 staging 或测试账号完成注册/登录/绑定/重置。
- Android/iOS 真机完成 TiRTC 初始化、连接、首帧、出声和对讲。
- 连续进出实时页 20 次，确认无麦克风占用和崩溃。
- Wi-Fi/蜂窝切换、设备离线、App 前后台切换。
- 知识文件上传和取消。
- 使用授权账号和两台设备验证建房、入房、在线人数、退房、默认收听和双方实体键发言；可控 fake 只证明 App 编排。

不使用 Widget Test 或 Mock Session 证明真实 `CONNECTED`/`MEDIA_PLAYING`。

## 16. CI 与代码质量

每个合并请求至少执行：

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --debug --no-codesign
```

工程要求：

- 使用 `flutter_lints` 并开启避免隐式 dynamic、未处理 Future 等必要规则。
- 生成的 `*.g.dart` 是否提交由团队统一；建议提交，减少 CI 和开发环境差异。
- 核心 Repository、Controller、网络解析和 RTC Session 需要单元测试。
- 不设全项目机械覆盖率门槛；核心业务层目标行覆盖率不低于 70%。
- 合并前必须通过格式化、静态分析、单测和至少 Android Debug 构建。

## 17. 开发顺序与依赖

```mermaid
flowchart LR
    FND["M0 工程基础"] --> AUTH["M1-A 账号"]
    AUTH --> DEV["M1-B 设备"]
    DEV --> LIVE["M1-C 实时音视频"]
    DEV --> AGENT["M2-A 智能体"]
    DEV --> CONTACT["M2-B 联系人"]
    LIVE --> QA["M3 稳定性与发布"]
    AGENT --> QA
    CONTACT --> QA
```

M2-A 和 M2-B 可在 M1-B 后并行开发。实时链路应尽早在 M1-C 前半段做 SDK Spike，避免最后才暴露平台依赖问题。

## 18. 开发需求清单

### 18.1 M0 工程基础

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| FND-001 | P0 | 创建 Android/iOS Flutter 工程，确定应用名、包名和最低系统版本 | Android API 24、iOS 13.0 配置生效，两个平台空工程可构建 |
| FND-002 | P0 | 引入 Riverpod、go_router、Dio、安全存储、JSON、权限、文件选择和测试依赖 | `flutter pub get` 成功，依赖锁文件生成 |
| FND-003 | P0 | 建立 feature-first 目录和依赖 Provider | App 启动无循环依赖，core 不依赖 feature |
| FND-004 | P0 | 实现 AppConfig 和单一应用配置文件 | Base URL 与 HTTP 日志开关可配置，配置无效时启动即报可读错误 |
| FND-005 | P0 | 实现 Web 风格 Material 3 主题、品牌标识和基础 Async/错误/空态组件 | 颜色、排版、圆角、边框和状态组件符合第 13 章；现有页面无溢出 |
| FND-006 | P0 | 实现 ApiClient、Envelope、Failure 和 ServiceKind | user/ai/call 三类响应可正确区分 |
| FND-007 | P0 | 实现 AuthInterceptor 和并发 401 通知 | 多请求同时 401 只触发一次 Session 失效 |
| FND-008 | P0 | 实现 SessionStore 和 SessionController | Token 使用 Secure Storage，退出后完全清理 |
| FND-009 | P0 | 实现 Router 和登录守卫 | 启动无登录页闪烁，业务路由受保护 |
| FND-010 | P0 | 实现脱敏 AppLogger | Token、密码、验证码、Bearer Token 不出现在日志 |
| FND-011 | P0 | 建立单测 Fixture、Mock Repository 和 FakeRtcSession | Controller 测试不依赖真实网络和 SDK |
| FND-012 | P0 | 配置格式化、analyze、test 和基础 CI | 本地与 CI 命令一致并通过 |

### 18.2 M1-A 账号模块

> 实施状态（2026-08-20）：AUTH-001、AUTH-003 至 AUTH-008 已完成；AUTH-002 已完成 Android/iOS 共用的 WebView Gateway，Android 线上易盾运行验证通过，iOS device build 通过，易盾交互仍需 iOS 真机补验。详见 [M1-A 实施记录](./plans/initial/m1a-auth-implementation-report.md)。

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| AUTH-001 | P0 | 实现 CaptchaConfig 获取和 CaptchaGateway 接口 | captcha_id 为空可跳过，非空进入验证流程 |
| AUTH-002 | P0 | 确定并实现易盾 Flutter/平台桥接/WebView 方案 | Android/iOS 均能返回 captcha_id、validate、user |
| AUTH-003 | P0 | 实现登录页面和接口 | 复用认证卡片骨架并对齐 Web 视觉；成功保存 Token 并进入设备页；4091、40012 有明确提示 |
| AUTH-004 | P0 | 实现注册发码和 60 秒倒计时 | 重复点击受控，页面销毁后定时器释放 |
| AUTH-005 | P0 | 实现注册表单和接口 | 6 位验证码、密码长度和一致性校验正确 |
| AUTH-006 | P0 | 实现找回密码发码和重置 | 不泄露邮箱是否已注册，成功后回登录并清旧 Session |
| AUTH-007 | P0 | 实现退出登录 | 安全存储、用户缓存和实时 Session 全部释放 |
| AUTH-008 | P1 | 补齐 Auth Repository、Controller 和 Widget 测试 | 主流程和主要错误码测试通过 |

### 18.3 M1-B 设备模块

> 实施状态（2026-08-20）：DEV-001 至 DEV-011 已完成。设备全部用户侧接口、四态列表、下拉刷新、配额门禁、两种绑定、命名、重置、能力展示和自动化测试均已实现。详见 [M1-B 实施记录](./plans/initial/m1b-device-implementation-report.md)。

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| DEV-001 | P0 | 实现 DeviceSummary、Quota、RtcToken 模型 | 保留全部媒体能力字段，未知可选字段兼容 |
| DEV-002 | P0 | 实现 DeviceRepository 全部用户侧设备接口 | quota/list/name/bind/bindById/reset/rtcToken 可调用 |
| DEV-003 | P0 | 实现 Web 风格设备列表 loading/empty/error/data 状态 | 顶栏、卡片、空态符合第 13 章；API 失败不显示为空设备 |
| DEV-004 | P0 | 实现下拉刷新和数量显示 | 刷新期间旧列表可保留，失败可重试 |
| DEV-005 | P0 | 实现配额检查和添加设备入口 | quota <= 0 阻止进入绑定并提示扩容 |
| DEV-006 | P0 | 实现验证码绑定 | 仅 6 位数字可提交，4002/5001/6002/6004 正确提示 |
| DEV-007 | P0 | 实现设备 ID 绑定 | 基础格式校验，4040/6002/6004 正确提示 |
| DEV-008 | P0 | 实现设备命名 | 最多 13 个 Unicode 字符，成功后列表刷新 |
| DEV-009 | P0 | 实现设备重置二次确认 | 成功后设备和配额刷新，失败保留当前页面 |
| DEV-010 | P1 | 实现设备能力和在线状态展示 | 摄像头、带屏、在线、MAC、绑定时间符合需求 |
| DEV-011 | P1 | 补齐设备 Repository/Controller/Widget 测试 | 列表、绑定、命名、重置主要场景覆盖 |

### 18.4 M1-C TiRTC 实时模块

> 实施状态（2026-08-21）：RTC-001 至 RTC-018 已完成代码、自动化测试和 Android/iOS 构建验证；Android 模拟器真实链路已达到 INITIALIZED、CONNECTED、MEDIA_PLAYING。RTC-004 的真机权限弹窗、RTC-019 的真机对讲以及 RTC-020 的连续 20 次稳定性测试仍待真机验收。详见 [M1-C 实施记录](./plans/initial/m1c-tirtc-implementation-report.md)。

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| RTC-001 | P0 | 引入并锁定 `tirtc_flutter: 2.3.1` | `flutter pub get` 成功，包内 README 已核对 |
| RTC-002 | P0 | 配置 Android TiRTC Maven 仓库 | Android Debug 构建能解析 AAR |
| RTC-003 | P0 | 配置 iOS 13.0 和原生依赖 | iOS no-codesign 构建通过 |
| RTC-004 | P0 | 配置 Android/iOS 麦克风权限说明 | 真机权限弹窗和系统设置引导正常 |
| RTC-005 | P0 | 实现 MediaContract、RtcRuntime、RtcSession 接口 | stream 10/11/14 集中定义，UI 不直接依赖 SDK |
| RTC-006 | P0 | 实现 RtcRuntime 幂等初始化 | 并发调用只初始化一次，失败可重新发起 |
| RTC-007 | P0 | 实现 TiRtcSession 对象创建和回调注册 | Conn/Outputs/Input 均由 Session 独占 |
| RTC-008 | P0 | 实现 Token -> 初始化 -> attach -> connect -> subscribe 流程 | connected 后才订阅，返回 0 不误判成功 |
| RTC-009 | P0 | 实现 `videoOutput.view()` 页面挂载 | 视频状态 rendering 后显示首帧成功状态 |
| RTC-010 | P0 | 实现远端音频播放和静音 | playing 状态可观察，静音不影响视频 |
| RTC-011 | P0 | 实现按住说话 | G.711A/8 kHz/mono/AEC，按下 start、松开/取消 stop |
| RTC-012 | P0 | 实现权限拒绝和永久拒绝状态 | 不循环弹权限，永久拒绝可跳系统设置 |
| RTC-013 | P0 | 实现连接失败和最多一次自动重试 | 超时后可手动重试，无无限重连 |
| RTC-014 | P0 | 实现后台、返回、退出登录释放流程 | 对讲停止，输入/输出/连接按序 dispose |
| RTC-015 | P0 | 实现迟到回调和重复 dispose 防护 | 快速进出页面不更新已销毁 State、不崩溃 |
| RTC-016 | P1 | 实现 `in_call` 非阻塞提示 | 提示后用户仍可尝试连接 |
| RTC-017 | P1 | 实现连接、首帧、音频和对讲诊断时间线 | 日志无 Token，可定位每阶段耗时和错误码 |
| RTC-018 | P0 | 完成 FakeRtcSession 单测 | 状态机、重试、后台和释放顺序覆盖 |
| RTC-019 | P0 | 完成 Android/iOS 真机联调 | 达到 INITIALIZED、CONNECTED、MEDIA_PLAYING 和对讲验收 |
| RTC-020 | P0 | 连续进出实时页 20 次稳定性测试 | 无麦克风残留、崩溃、黑屏对象和旧回调污染 |

### 18.5 M2-A 智能体与 AI 资源

> 实施状态（2026-09-22）：角色、知识库、MCP 与设备插件只读边界的客户端实现已进入收口；自动化、构建和独立复核通过后仍只达到 `implementation_complete / qualification_pending`。插件写合同、生产 CRUD/上传清理、Android/iOS 音色试听及试听后的 TiRTC 音频/对讲是真实完成门槛。

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| AI-001 | P0 | 实现角色、音色、绑定和资源模型 | 动态 config 安全解析，ali_rag 可显式 null |
| AI-002 | P0 | 实现 AgentRepository | 角色 CRUD、默认角色、音色、设备绑定完整 |
| AI-003 | P0 | 实现 AiResourceRepository | 知识库、文件、MCP、设备插件完整 |
| AI-004 | P0 | 实现角色列表、搜索和当前绑定 | 默认角色只读，当前角色状态正确 |
| AI-005 | P0 | 实现角色新建/编辑 Draft | 未保存不发请求，错误后保留全部输入 |
| AI-006 | P0 | 实现音色过滤、试听、语速和音调 | 试听生命周期可停止，0.5-2.0 校验正确 |
| AI-007 | P0 | 实现模型、长期记忆和知识库选择 | 保存请求结构与 Web 等价 |
| AI-008 | P0 | 实现角色保存、删除和设备绑定 | 删除已绑定角色后页面回退默认状态 |
| AI-009 | P0 | 实现知识库索引 CRUD | 默认资源权限错误正确处理 |
| AI-010 | P0 | 实现文件选择、上传进度、取消和删除 | multipart 正确，页面退出可取消上传 |
| AI-011 | P0 | 实现文档与知识库关联/取消关联 | document_ids 正确更新，清空关系可生效 |
| AI-012 | P0 | 实现 MCP 工具 CRUD | URL、协议、启用和 BearerToken 表单正确 |
| AI-013 | P0 | 实现设备插件宽容读取；写入合同探针后再启用 CRUD | 当前列表/详情/角色选择可用；未确认 action/参数合同前无猜测性 writer |
| AI-014 | P0 | 实现 AI 配额、40300、40400、50200 错误处理 | 不丢表单，越权资源不可继续编辑 |
| AI-015 | P1 | 补齐 Repository/Controller/Widget 测试 | 角色、资源、上传和错误主场景覆盖 |

### 18.6 M2-B 联系人

> 实施状态（2026-08-21）：CON-001 至 CON-011 已完成代码、自动化测试、Android/iOS 构建和 Android 模拟器真实只读接口验证。跨账号申请、审批及线上写操作仍需使用双测试账号完成一次端到端联调。详见 [M2-B 实施记录](./plans/initial/m2b-contact-implementation-report.md)。

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| CON-001 | P0 | 实现 device/manual/auto/voip 联系人模型 | 可选字段和三类权限正确 |
| CON-002 | P0 | 实现 ContactRepository | contacts/pending/request/respond/remark/delete 完整 |
| CON-003 | P0 | 实现设备选择和联系人加载 | 从设备页进入默认选中目标设备 |
| CON-004 | P0 | 实现待审批独立分区 | pending 失败不影响联系人列表显示 |
| CON-005 | P0 | 实现添加联系人 | 禁止加自己，同账号 accepted、跨账号 pending 正确提示 |
| CON-006 | P0 | 实现同意和拒绝 | 成功后刷新 pending 和 contacts |
| CON-007 | P0 | 实现备注 | 最多 64 Unicode 字符，空值可清除 |
| CON-008 | P0 | 实现删除 manual 联系人 | 二次确认，auto/voip 不显示错误删除入口 |
| CON-009 | P0 | 实现 call-server HTTP 200 业务错误解析 | 40205/40206/40207/40209/40211 可区分 |
| CON-010 | P1 | 实现手动刷新 | 不直连 MQTT，不把轮询作为首期必需 |
| CON-011 | P1 | 补齐 Repository/Controller/Widget 测试 | 三类联系人和主要错误码覆盖 |

### 18.7 M2-C 多人对讲

> 实施状态（2026-09-22）：客户端实现进行中；自动化、构建和独立复核通过后仍只达到 `implementation_complete / qualification_pending`。真实 API 主干与双设备实际音频是最终完成门槛。

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| GROUP-001 | P0 | 实现房间快照、状态和卡片摘要模型 | 八种状态、未知 fallback、可空字段与 leave identity 安全解析 |
| GROUP-002 | P0 | 实现 GroupTalkRepository | GET/create/join/leave path、body、envelope 和错误传播正确 |
| GROUP-003 | P0 | 实现 GroupTalkController | 输入边界、busy gate、命令快照、单次校验、迟到响应和 assignment 竞态正确 |
| GROUP-004 | P0 | 接入设备卡摘要和四入口导航 | 最多 4 并发、单卡失败隔离、旧 generation 不覆盖、返回后刷新 |
| GROUP-005 | P0 | 实现原生多人对讲页 | 创建、加入、状态、同步警告、二次确认退出和大字体布局可用 |
| GROUP-006 | P0 | 完成自动化、构建和独立复核 | 无 high/medium；客户端闭包通过但不冒充真实房间/音频资格 |
| GROUP-007 | P0 | 完成真实 API 与双设备音频资格 | 同房在线人数、退出、默认收听及双方实体键发言实际通过 |

### 18.8 M3 稳定性与发布

| ID | 优先级 | 开发需求 | 完成标准 |
|---|---|---|---|
| QA-001 | P0 | 完成全量 format/analyze/test | CI 全绿，无阻断 lint |
| QA-002 | P0 | 完成 Android Debug/Release 构建检查 | 依赖、权限和混淆配置正常 |
| QA-003 | P0 | 完成 iOS no-codesign 和签名构建检查 | Pod、最低版本、权限文案正常 |
| QA-004 | P0 | 完成核心闭环集成测试 | 登录 -> 绑定 -> 列表 -> 实时 -> 对讲可执行 |
| QA-005 | P0 | 完成弱网和前后台测试 | 无无限 loading、资源泄漏和重复操作 |
| QA-006 | P0 | 完成安全检查 | 安装包、源码、日志无服务端密钥和完整 Token |
| QA-007 | P1 | 完成视觉走查、大字体、横屏、平板和无障碍检查 | 登录和设备页与 Web 视觉语言一致；关键页面无溢出，按钮语义可识别 |
| QA-008 | P1 | 形成联调问题记录和已知限制 | 未完成项有负责人、条件和复现步骤 |
| REL-001 | P0 | 固化单一 App 配置与发布检查 | 发布包读取 `config/app_config.json`，服务地址和 HTTP 日志开关可追踪 |
| REL-002 | P0 | 固化版本号和发布检查表 | SDK/服务环境/App 版本可追踪 |

M3 已于 2026-08-21 完成代码、自动化、安全预检、单一配置、CI 和 Android/iOS 未签名 Debug/Release 构建。正式签名与真机弱网/媒体/对讲仍需外部凭据和设备，详见 [M3 实施记录](./plans/initial/m3-stability-release-report.md) 与 [发布检查表](./release-checklist.md)。

## 19. 阶段验收门禁

| 阶段 | 必须满足 | 不可替代为 |
|---|---|---|
| DOCS_READY | 当前 TiRTC 文档、SDK 版本和平台要求已确认 | 历史缓存或模型记忆 |
| INTEGRATED | 依赖、配置、接口、页面和 SDK 封装完成 | 只有 UI Demo |
| BUILT | Android/iOS 目标构建通过 | `flutter analyze` 通过 |
| INITIALIZED | 真机 `TiRtc.initialize` 成功 | App 启动成功 |
| CONNECTED | 真机状态回调进入 connected | `connect()` 返回 0 |
| MEDIA_PLAYING | 视频 rendering、音频 playing 且实际可见可听 | 仅连接成功 |
| TALKBACK | 输入 running，设备端实际收到并播放 stream 14 | 仅获得麦克风权限 |

M1 发布最低门禁：BUILT + Android/iOS 真机完成 CONNECTED、MEDIA_PLAYING、TALKBACK。

## 20. Definition of Done

一个开发任务只有同时满足以下条件才可关闭：

- 代码位于正确模块，依赖方向符合本架构。
- 错误、空、加载和成功状态均有处理。
- 写操作防重复提交，必要的删除/解绑有二次确认。
- Token、密码和密钥不进入日志或普通存储。
- Controller/Repository 的关键逻辑有自动化测试。
- 通过 format、analyze、相关 test 和目标平台构建。
- 涉及 RTC 时完成对应真机验证层级，不越级描述结果。
- 用户可见行为与需求文档一致，新增差异已更新文档。

## 21. 已验证事实、待联调项与阻塞项

### 21.1 已验证事实

- 当前候选 TiRTC Flutter/native 身份统一由[发布检查表](./release-checklist.md)维护；2026-09-23 执行预检解析结果为 Flutter 2.5.0、Android/iOS native 2.5.0。
- Flutter SDK 要求 Flutter `>=3.13.0`、Dart `>=3.1.0 <4.0.0`。
- TiRTC Android 最低支持 API 21；当前 Flutter 3.41 工具链最低支持 API 24，因此 App 实际最低版本为 Android API 24、iOS 13.0。
- SDK 提供连接、音视频输出、视频 View、订阅、麦克风输入和显式 dispose 能力。
- 当前 ThingConnect 固定使用远端音频 stream 10、远端视频 stream 11、对讲 stream 14。
- App 从业务服务获取 Token，不签发 Token，不直连 MQTT。

### 21.2 待联调项

- 易盾在 Android/iOS 的最终接入方式。
- 核对当前候选版本的 `tirtc_flutter` 包内 README 与 Gradle/Pod 实际解析的依赖。
- 真实设备 G.711A 8 kHz stream 14 播放。
- Android/iOS 真机初始化、连接、首帧、声音和对讲。
- AI 文件上传网关大小和允许 MIME。
- App 进入后台后是否在未来版本支持保活。
- Android/iOS 真机弱网切换、前后台自动重连和连续 20 次进出。
- Android 正式 keystore 签名、iOS Archive/Validate App 与覆盖升级安装。

### 21.3 当前阻塞项

代码和未签名构建无阻塞。正式发布仍缺少 Android keystore、Apple Team/Provisioning Profile、测试账号、在线设备与 Android/iOS 真机；在这些条件齐备前不得宣称正式签名、真实 `MEDIA_PLAYING` 或 `TALKBACK` 验收通过。

## 22. 当前实施状态与下一步

M0、M1-A 账号、M1-B 设备、M1-C TiRTC 代码、M2-A 智能体与 AI 资源、M2-B 联系人、M2-C 多人对讲及 M3 稳定性/发布自动化已完成工程实施并形成对应记录。设备插件写入仍受线上合同探针停线；在真实账号、设备与真机资格完成前不得把自动化或构建结论改写为产品发布资格。

下一步是完成当前候选的自动化、双端未签名构建与独立复核，并准备签名凭据、专用测试账号、在线设备和 Android/iOS 真机，执行发布检查表中的生产 CRUD/清理、真实媒体、弱网、20 次进出与正式签名门禁；同时可补充 M2-B 双账号跨账号申请和审批联调。

## 23. 资料依据

- [ThingConnect Flutter App 需求文档](./thingconnect-flutter-app-requirements.md)
- [TiRTC Flutter SDK 接入](https://docs.tange.ai/products/tirtc/guides/sdk-integration/flutter.html)
- [TiRTC Flutter API](https://docs.tange.ai/products/tirtc/api-reference/flutter.html)
- [TiRTC 连接设备](https://docs.tange.ai/products/tirtc/guides/connection.html)
- [TiRTC 播放音视频](https://docs.tange.ai/products/tirtc/guides/real-time-audio-video.html)
- [TiRTC 语音对讲](https://docs.tange.ai/products/tirtc/guides/voice-talkback.html)
- [TiRTC Flutter SDK 更新记录](https://docs.tange.ai/products/tirtc/release-notes/flutter.html)
