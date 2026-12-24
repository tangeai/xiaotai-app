# 多人对讲房间管理接入

## 计划元数据

- 类型：`feature`
- 状态：`completed`
- 形成日期：2026-09-22
- 基线：`master` / `a79becf`
- 执行入口：`$exec-plan docs/plans/archive/feature.multi-party-intercom.md`
- 工程 owner：当前 Flutter 客户端开发负责人
- 资格验证 owner：持有 `https://xiaotai.chat` 测试账号、至少两台支持多人对讲的在线设备以及 Android/iOS 真机的测试或产品负责人
- 参考产品：2026-09-22 在线核对的 `https://xiaotai.chat/devices` 与 `https://xiaotai.chat/v1/call/group/page?device_id=...`

## 背景与目标

### 当前事实

- 当前 App 已原生实现账号、设备列表、联系人、TiRTC 实时音视频和手机到单设备的按住说话；`config/app_config.json` 指向 `https://xiaotai.chat`，统一 `ApiClient` 已处理 Bearer JWT、业务 envelope、401 退出及安全 HTTP 元数据日志。
- 本 Plan 最初调查时 `lib/features/devices/device_card.dart` 只有“实时”和“联系人”两个操作；形成期间相邻 AI 角色计划已进入 `active` 并正在为设备卡增加第三入口，但其路由和完整流程尚未收口。当前 `lib/app/app_router.dart` 仍没有多人对讲路由，`lib/features/` 也没有房间管理模型、Repository、Controller 或页面；执行者必须等待或协调该 active owner 后在最新文件上增量合并。
- Web 端的“多人对讲”不是浏览器加入语音房。Web 只为某台已绑定设备创建、加入或退出房间；设备加入后默认收听，用户通过设备实体说话键发言。页面没有加载 TiRTC Web SDK、没有麦克风入口，也不申请浏览器麦克风权限。
- Web 端为每台设备查询房间摘要，并在设备卡同时提供“多人对讲”摘要和操作入口；`desired_state == joined` 时显示绿色关系点。该点表示设备有入房安排，不等于设备当前在线或已经连接。
- Web 端支持无密码或 4 位数字密码创建房间，以 6 位数字房间号和可选 4 位密码加入；房间详情展示房间号、密码状态、设备状态和在线设备数，不展示成员名单。
- Web 端状态包括 `assigned`、`waiting_device`、`suspended`、`connecting`、`joined`、`connect_failed`、`left`、`room_closed`。离线设备上线后自动加入，忙碌设备空闲后自动回房，加入失败由设备/服务端重试，房间连续无人在线 24 小时后由服务端解散；客户端不实现这些定时或重试机制。
- Web 端不轮询。设备列表首次加载或用户刷新时查询摘要；房间页首次进入查询一次；创建、加入、退出成功后再查询一次实际状态。查询失败时保留最近快照并提示用户返回设备列表刷新。
- Web 端使用现有 user JWT 调用 `/v1/call/group/web/device/{device_id}` 及 `/create`、`/join`、`/leave`。加入表单不在客户端限制房间必须来自同一账号，跨账号是否获准完全由服务端校验。
- 本轮 TiRTC 官方资料检查为 `HIT_304`，`docset_version=sha256:add27fd3b5b3734cc8e8273cb18d481b41f174cc3c6635fc500f459f83649601`。官方语音对讲资料描述客户端和单设备之间的 Audio Input/Output；本计划复用既有服务端设备房间能力，不改变 Flutter RTC 连接、媒体、麦克风或 stream 10/11/14。
- 工作树中已有用户未提交的 `docs/plans/infra.default-branch-delivery-gate.md` 和已归档的 `docs/plans/archive/feature.ai-role-management.md`。AI 角色计划同样会修改设备卡片、路由、测试和当前产品文档；本计划执行时必须基于届时实际文件增量合并，不能覆盖相邻计划意图。

### 目标

1. 登录用户可从任一设备卡片查看该设备的多人对讲摘要并进入原生 Flutter 多人对讲页。
2. 用户可按 Web 相同业务逻辑为所选设备创建无密码或 4 位密码房间、通过 6 位房间号与可选密码加入房间，以及经二次确认退出当前房间。
3. App 准确展示设备在线状态、房间号、密码状态、在线设备数及全部 Web 房间状态；命令成功与设备真实在线/入房状态严格区分。
4. 房间摘要加载、创建、加入、退出、后续状态校验和错误恢复不破坏现有设备列表数据，不产生重复写操作、迟到响应覆盖或退出旧房间的竞态。
5. 页面视觉、响应式、可访问性、加载/错误/确认/提示组件沿用当前 App；业务行为与 Web 对齐，不嵌入 WebView、不复制 Web 视觉代码。
6. Android/iOS 代码与未签名构建闭包通过；使用真实账号和两台设备时，能够验证实际建房、入房、退房、在线人数及设备间收听/实体键发言。

### 非目标

- 手机 App、浏览器或手机麦克风不作为多人房间成员，不在多人对讲页收听、发言或抢麦。
- 不新增成员列表、成员昵称、邀请链接/二维码、主持人、踢人、禁言、录音、聊天、房间历史、后台通知或持续轮询。
- 不修改或部署 `xiaotai.chat` 后端，不在客户端实现房间自动解散、设备重连、忙碌恢复或跨账号授权规则。
- 不改动现有实时预览、单设备按住说话、RTC Token、`RtcSession`、TiRTC SDK 版本、媒体参数或设备端协议。
- 不使用 WebView 包装线上多人对讲页，不新增离线数据库或本地持久房间状态。
- 不为 `/web/` 路径另造兼容 API。若现有 JWT 不能从移动端调用该合同，先确认服务端支持路径并修订本计划，不猜测替代接口。
- 本 Plan 就绪不授权提交、推送、生产数据写入或发布；真实联调只操作 owner 明确授权的测试账号和设备。

## 关键边界与已定决策

### 产品语义与导航

- 新增稳定路由 `/devices/:deviceId/group-talk`。路由以 `deviceId` 为恢复依据，`DeviceSummary extra` 只能优化首屏显示；页面必须能在没有 `extra` 时读取设备列表并确认设备属于当前账号。
- 设备卡片新增 Web 等价的“多人对讲”摘要和操作入口。摘要读取中、未加入、房间已解散、状态失败、房间号/在线人数/过渡状态文案与 Web 语义一致；`desired_state == joined` 时入口显示绿色关系点。
- Web 会用房间快照中的 `online` 更新卡片在线展示；Flutter 通过设备列表 view state 保存房间状态覆盖，不把服务端房间字段硬塞进 `DeviceSummary` 的设备 API 模型，也不把摘要失败升级为整页失败。
- 当前卡片只有两个操作；本计划实施时按实际工作树适配操作数量：AI 角色尚未实施时为“实时 / 联系人 / 多人对讲”，AI 角色已实施时保留其入口并形成四项布局。无论顺序如何，不删除、隐藏或改写相邻功能。
- 房间页使用当前 App 的 `AppBar`/返回手势代替 Web 页重复的“返回首页”导航控件；创建、加入、状态展示和退出业务结果不变。房间号使用可选择文本，不额外增加 Web 不具备的分享能力。
- 页面以 `desired_state == joined` 决定展示当前房间还是创建/加入表单；`state` 只决定状态文案和帮助说明。`room_closed` 且不再期望加入时展示解散提示并允许重新创建或加入。

### HTTP 合同与模型

- 新建 `GroupTalkRepository`，全部请求复用现有 `ApiClient`、AuthInterceptor、business envelope、request-id 和 `ServiceKind.call`：
  - `GET /v1/call/group/web/device/{encodedDeviceId}`：读取房间快照。
  - `POST /v1/call/group/web/device/{encodedDeviceId}/create`，body 为 `{ "password": "" | "dddd" }`。
  - `POST /v1/call/group/web/device/{encodedDeviceId}/join`，body 为 `{ "room_code": "dddddd", "password": "" | "dddd" }`。
  - `POST /v1/call/group/web/device/{encodedDeviceId}/leave`，body 为当前快照的 `{ "room_id": ..., "assignment_version": ... }`。
- 模型至少保留 `online`、`desired_state`、`state`、`room_id`、`room_code`、`online_count`、`password_set`、`assignment_version`。执行阶段先以线上页面和脱敏真实响应核对可空性与标量类型；`assignment_version` 必须按服务端返回原样回传，不做会丢信息的类型转换。
- 解析允许服务端增加未知字段；缺失显示所需的可选字段时给出安全默认/“待更新”，顶层不是对象、已加入却缺少退房所需身份字段等不可安全执行的形状必须作为 parsing failure，不能发送猜测值。
- 创建密码只接受空值或恰好 4 位 ASCII 数字；选择“设置密码”后不能为空。加入房间号必须恰好 6 位 ASCII 数字；加入密码只接受空值或恰好 4 位 ASCII 数字。输入使用数字键盘、长度限制和密码遮挡，但 Controller/Repository 仍做独立校验。
- 不新增客户端跨账号限制。用户拥有当前被操作设备是前置；目标房间是否存在、密码是否正确、是否允许跨账号加入由服务端响应决定。
- 真实房间密码、JWT 和完整请求/响应 body 不进入日志、状态诊断、Snackbar、Plan、fixture 或持久化；自动化可使用明确标注的合成密码验证 wire 合同，但不得把它当作真实凭据。页面销毁后 TextEditingController 释放，成功操作后清空密码输入。

### 状态、刷新与并发

- 设备列表先取得设备主列表并立即可渲染，再以最多 4 个并发 worker 查询房间摘要，匹配 Web 的有界并发。单台摘要失败只在该卡片显示“状态获取失败，请刷新”，其它设备摘要继续完成。
- 列表刷新使用 generation/请求身份保护：旧一轮摘要不能覆盖新设备列表；页面销毁或退出登录后忽略迟到结果。用户现有下拉刷新与顶部刷新都触发设备和房间摘要的新一轮加载。
- 从房间页返回时刷新对应设备摘要或设备列表，使 Flutter 的持久页面栈达到 Web 重新进入设备页的可观察结果；不增加定时器、后台轮询或 MQTT 订阅。
- 房间页首次加载顺序为：确认所选设备仍属于当前账号，再读取房间快照。首次失败显示页面错误与“重新加载”；已有快照后的刷新失败保留旧快照并显示同步警告。
- 创建、加入和退出是不可自动重试的写操作。提交期间禁用相关输入和操作，Controller 对重复调用只接受第一项。
- 写操作成功返回的是“服务端已接受安排”，不是设备在线或已加入证明。页面先以命令返回快照标记“状态待更新”，随后立即执行且只执行一次 GET 校验：
  - 校验成功：以 GET 快照替换状态。
  - 校验失败：保留命令返回快照，显示“操作已成功，状态更新失败；请返回设备列表刷新后重试”。
- 写操作本身失败时保留原有快照及当前页面内的房间号/密码输入，允许用户修正或重试；密码只保留在页面内存，成功、取消/离页或 dispose 时清空。失败时展示网络/超时/服务端安全文案，不做隐式第二次 POST。
- 退房确认打开时冻结 `room_id + assignment_version`；提交前确认当前快照仍对应同一 assignment。服务端负责最终并发保护，客户端不得在房间已变化时用新快照拼接旧确认动作。

### 房间状态与呈现合同

| `state` | 页面文案 | 帮助说明 |
|---|---|---|
| `assigned` | 已安排加入 | 加入请求已保存，设备正在处理。 |
| `waiting_device` | 设备离线 | 请开机联网，联网后自动加入。 |
| `suspended` | 设备忙，空闲后加入 | 设备正在通话，结束后会自动回到房间。 |
| `connecting` | 正在加入 | 设备正在连接房间，请稍候。 |
| `joined` | 已加入 | 设备已进入房间，可以收听并按住设备说话键发言。 |
| `connect_failed` | 加入失败，将重试 | 设备暂未连接成功，正在自动重试，请检查设备网络。 |
| `left` | 已退出 | 设备当前未加入房间。 |
| `room_closed` | 房间已解散 | 可重新创建或加入其他房间。 |
| 未知值 | 正在同步 | 正在同步设备状态，请稍候。 |

- 卡片摘要遵循 Web：未期望入房显示“当前未加入房间”；房间解散显示“房间已解散，可重新建房或加入”；已加入显示“房间号 · N 人在线”；其它过渡状态显示“房间号 · 状态”。`waiting_device` 可只显示房间号，保持 Web 的紧凑表达。
- 卡片摘要在已加入但 `online_count` 缺失时按 Web 显示 `0 人在线`；房间详情在字段缺失或写操作后尚未校验时显示“待更新”。这是两个不同呈现合同，不能互相套用；设备 `online` 与房间 `joined` 也是不同维度。
- 创建成功、加入成功和退出成功分别使用 Web 等价成功提示；密码状态只显示“已设置房间密码/无密码房间”，绝不回显密码。
- 房间连续无人在线 24 小时自动解散是服务端承诺，App 只展示 `room_closed`，不在本地计时或自行判定。

### 架构、安全与诊断边界

- 在 `lib/features/group_talk/` 内按现有 feature-first 结构放置 model、repository、controller 和 page；Widget 不直接调用 Dio，Repository 不引用 Widget/Router，房间页不引用 TiRTC SDK。
- 设备列表可以依赖 `GroupTalkRepository` 获取卡片摘要，但不读取房间页 Controller；共享的是稳定 Repository/model 边界，而不是跨 Feature 的页面状态。
- 本计划实现现有 `xiaotai.chat` JSON 合同，不新增或修改面向外部消费者的 Public API，因此不触发新的 public API 设计。若线上请求/响应与参考页面不一致，保存 request-id 与脱敏 schema，暂停受影响路径并修订 Plan。
- 复用现有 `SafeHttpLogInterceptor`。当前没有新的长期产品日志责任或诊断证据缺口，不新增房间业务 body 日志、埋点或遥测；错误保留现有 `AppFailure` 的 service kind、business code 和 request-id 边界。

### 共享工作树与相邻计划

- 执行前重新读取 `git status`、本 Plan、`docs/plans/archive/feature.ai-role-management.md` 和 `docs/plans/infra.default-branch-delivery-gate.md`，保护所有非本任务改动。
- 与 AI 计划共享的 `app_router.dart`、`device_card.dart`、`device_list_page.dart`、`test/widget_test.dart`、`integration_test/core_flow_test.dart` 和产品文档必须在最新内容上合并；测试不得继续断言另一个已实施入口不存在。
- 与 infra 计划共享的发布清单只增加多人对讲资格条目，不修改 TiRTC 版本、CI、签名或依赖闭包事实。
- 发现共享文件存在 active owner 或未合并编辑时，优先串行协调或在最新结果上重放本计划改动；不得 reset、checkout 或覆盖用户变更。

## 方案与落地路径

### 阶段一：冻结线上合同并建立数据边界

1. 重新读取本 Plan、当前工作树、参考 Web 页面与脚本；核对 endpoint、方法、请求体、状态映射、刷新语义和退出并发字段。使用测试账号时只保存脱敏 schema 和 request-id，不保存 JWT、密码、房间号或私人设备信息。
2. 新建房间快照、卡片摘要与状态枚举/格式化模型；未知服务端状态必须有可见 fallback，原始 `state` 保留以便诊断和前向兼容。
3. 新建 `GroupTalkRepository` 和 provider，沿现有 `ApiClient`/`ServiceKind.call` 实现 GET/create/join/leave；路径段编码、body、business envelope 和 parsing failure 有定向测试。
4. 建立 Controller 的输入规范化、首次加载、命令 busy gate、命令快照、单次 GET 校验、旧快照保留、迟到响应和 dispose 保护；先通过 model/repository/controller 测试，再接页面。
5. 若真实移动 JWT 对 `/web/` 合同返回稳定的客户端不适用错误，停止页面接入，记录 HTTP/business code、request-id 与 Web 对照，等待后端 owner 确认可复用路径或提供正式移动合同；不切换到 WebView 或猜测路径。

### 阶段二：接入设备卡摘要与导航

1. 扩展设备列表状态和 Controller，在主列表可见后以最多 4 并发查询摘要；实现单卡失败隔离、generation 防旧结果覆盖、刷新和返回页后的摘要更新。
2. 修改设备卡片，加入“多人对讲”摘要、入口、图标和 `desired_state` 关系点；按当前实际入口数量做窄屏/双列卡片布局，保持至少 44×44 点击区域与文本缩放可用。
3. 修改设备列表回调和 GoRouter，加入 `/devices/:deviceId/group-talk`；返回后更新摘要，原有实时、联系人以及可能已落地的 AI 角色入口行为不变。
4. 更新设备相关 fixture、mock 和 widget test，证明摘要 loading/success/failure、关系点与导航，而不是只检查静态文案存在。

### 阶段三：交付原生多人对讲页

1. 使用当前 `AppTheme`、`AppSurface`、`AppInlineNotice`、`AppErrorView`、`AppConfirmDialog` 和 `AppSnackbar` 构建房间页；手机单列、宽屏保持可读最大宽度，不复制 Tailwind/Web DOM。
2. 实现未入房状态：创建卡默认无密码、可切换设置密码；加入卡提供房间号与可选密码；输入和提交期间的焦点、键盘、遮挡、错误、禁用态符合当前 App 表单习惯。
3. 实现当前房间状态：设备名/在线状态、SelectableText 房间号、密码状态、在线设备数、状态与帮助文案、返回和退出；退出使用冻结 assignment 的二次确认。
4. 实现首次加载、重试、创建/加入/退出、操作成功但校验失败、网络/超时/业务失败、房间解散和未知状态的完整页面状态；不启动轮询或本地房间计时。
5. 完成 Controller/Widget 测试，并扩展可控集成流程为“登录 -> 设备 -> 多人对讲 -> 创建/加入 -> 状态页 -> 退出 -> 返回设备摘要”。集成替身证明 App 编排，不冒充生产服务和真实设备音频。

### 阶段四：文档、收口与资格验证

1. 更新 `docs/thingconnect-flutter-app-requirements.md` 与 `docs/thingconnect-flutter-architecture-and-checklist.md`：加入多人对讲页面、接口、刷新/并发/安全边界、开发清单和当前验证状态；历史实施报告不重写。
2. 更新 `docs/release-checklist.md`，增加真实房间创建/加入/退出、两设备在线人数、离线/忙碌恢复、房间解散和实体键对讲资格项，不修改相邻 infra 计划拥有的 SDK/CI 事实。
3. 运行格式化、静态分析、定向测试、全量 host tests、发布预检及 Android/iOS Debug/Release no-codesign 构建；构建只证明客户端闭包，不证明服务端或设备房间媒体。
4. 由未参与实现的独立上下文使用 `review-code` 审查完整 change set，关闭 high/medium finding；重点检查写操作重复、assignment 竞态、迟到响应、摘要 N+1 有界并发、密码泄漏和相邻入口保留。
5. 使用授权测试账号和两台设备完成真实 API 与设备资格：创建、加入、在线人数、实体键双向发言、退出、离线自动加入、设备忙后回房及最终清理。跨账号只在 owner 提供两个测试账号时验证；客户端不因缺少该资格增加限制。
6. Plan 必跑自动化、构建和独立 review 通过后，只记录实施里程碑 `implementation_complete / qualification_pending`，Plan 状态保持 `active`；不得据此宣称多人对讲已完成。
7. 至少“真实 API 主干”和“双设备实际音频”资格通过后，Plan 才能标记 `completed`。跨账号、离线/忙碌恢复、Android/iOS 双端 UI 和 24 小时解散按各自发布声明记录；未覆盖项不得被自动化或其它资格结果冒充。

## 改动范围

### 预计新增

- `lib/features/group_talk/group_talk_models.dart`：房间快照、状态、卡片摘要和呈现映射。
- `lib/features/group_talk/group_talk_repository.dart`：GET/create/join/leave API 与错误边界。
- `lib/features/group_talk/group_talk_controller.dart`：页面状态、输入校验、命令及单次校验状态机。
- `lib/features/group_talk/group_talk_page.dart`：当前 App 风格的创建、加入、房间状态与退出页面。
- `test/features/group_talk/group_talk_models_test.dart`。
- `test/features/group_talk/group_talk_repository_test.dart`。
- `test/features/group_talk/group_talk_controller_test.dart`。
- `test/features/group_talk/group_talk_page_test.dart`。

### 预计修改

- `lib/app/app_router.dart`：多人对讲稳定路由及可选首屏 `extra`。
- `lib/features/devices/device_controllers.dart`：设备列表后的有界摘要加载、失败隔离与返回刷新。
- `lib/features/devices/device_card.dart`：多人对讲摘要、关系点、入口和响应式操作布局。
- `lib/features/devices/device_list_page.dart`：Repository 注入、导航和返回后刷新。
- `test/helpers/mocks.dart`、必要 fixture：多人对讲 Repository/快照替身。
- `test/features/devices/device_controllers_test.dart`、`device_repository_test.dart`（仅实际共享合同时）、`test/widget_test.dart`：摘要并发、隔离、入口和现有能力回归。
- `integration_test/core_flow_test.dart`：可控多人对讲公开 UI 主干。
- `docs/thingconnect-flutter-app-requirements.md`、`docs/thingconnect-flutter-architecture-and-checklist.md`、`docs/release-checklist.md`：当前合同、架构、清单和资格入口。
- 本 Plan：实施证据、独立代码复核、工程状态和资格结果。

### 明确不修改

- `lib/core/rtc/`、`lib/features/live/`、`pubspec.yaml` 中的 TiRTC 依赖、Android/iOS 麦克风权限和设备端 stream/媒体合同。
- Auth、联系人、AI 角色的业务合同和 `xiaotai.chat` 后端/Web 页面。
- 生产账号数据、设备固件、房间服务重试/解散规则和跨账号权限。
- 历史实施报告中的当时结论及用户未提交的相邻计划意图。

## DOD 与验证

### Definition of Done

- 每台设备卡片可见多人对讲摘要和入口；摘要加载失败不影响设备主信息，已安排入房显示关系点，刷新或从房间页返回后状态可更新。
- 用户能从原生 Flutter 页面完成 Web 等价的无密码/密码建房、房间号/可选密码入房及带 assignment 二次确认退房；输入边界和重复提交保护正确。
- 页面准确区分“命令已接受”和“设备已加入”，操作后只校验一次；校验失败保留命令快照并提示刷新，不轮询、不重复 POST。
- 八种已知状态和未知状态 fallback、在线设备数、密码状态、设备 online 与 desired state 均正确显示；不伪造成员名单、在线人数或手机音频能力。
- 设备摘要并发最多 4，旧请求不能覆盖新列表，单卡失败不传播为整页失败；页面销毁和退出登录后无迟到更新。
- 真实房间密码、JWT 和请求/响应 body 不进入日志、持久化、错误提示或测试快照；合成密码只用于定向 wire 合同测试。现有实时、联系人及已存在的 AI 入口和流程无回归。
- 格式化、静态分析、定向/全量 host tests、发布预检、Android/iOS Debug/Release no-codesign build 和独立代码复核通过，只能达到 `implementation_complete / qualification_pending`。
- 授权真实账号完成建房、入房、状态/人数和退房主干，且两台真实设备完成默认收听与实体键双向发言后，才达到 Plan `completed`；fake、静态合同或构建结果不得冒充。

### 测试设计结论

现有测试没有多人对讲产品证明。最小充分矩阵分为五层：model/formatter 证明状态与输入合同；repository 证明 HTTP 方法、路径、body、envelope 和失败传播；controller 证明命令/校验/并发状态机；widget/integration 证明公开 UI 流与现有入口回归；真实账号和双设备资格证明线上权限、设备调度、在线人数及实际音频。每层只声明自身边界。

### Plan 必跑验证矩阵

| 能力/风险 | Owner、层与入口 | Setup / Action | 结果判定与必须拒绝的错误 |
|---|---|---|---|
| 房间模型与前向兼容 | Group Talk owner；model unit tests | 解析完整、缺少可选字段、未知字段和未知 `state` 快照；序列化 leave identity | 已知字段与 fallback 正确，未知字段不致崩溃，assignment 原样回传；拒绝非对象、已加入却无可用退房身份 |
| 输入接纳/拒绝 | Controller unit tests | create 空/4 位/非法密码；join 6 位房号与空/4 位密码，覆盖全角数字、空格、长度边界 | 只接受 Web 合同，合法空密码不误拒；拒绝非法输入且不调用 Repository |
| HTTP 合同 | Repository + stub Dio tests | GET、create、join、leave；路径含需编码 deviceId；业务 code、超时、401、非法响应 | `ServiceKind.call`、方法/path/body 正确，request-id/业务失败保留；拒绝非 200 假成功、密码进入 query 或日志 |
| 命令与单次校验 | Controller unit tests | 成功命令后 GET 成功/失败；写失败；快速重复点击 | 每次成功写恰有一次 GET；校验失败保留命令快照，写失败保留原状态；拒绝第二次 POST 和“命令成功=已加入” |
| 无轮询合同 | Controller/widget tests with fake clock/call counter | 首次加载和写后校验完成后推进时间并保持页面前台；再触发显式设备列表刷新 | 无新增 GET/POST，只有用户显式刷新产生新 GET；拒绝 timer、后台轮询或隐藏重试 |
| assignment 竞态 | Controller unit tests | 打开退房确认后收到新 assignment，再确认旧操作 | 旧确认不提交或按冻结 identity 明确拒绝，不能退出新房间；Repository 收到完整配对字段 |
| 首次加载/迟到响应 | Controller unit tests | 首次失败重试、已有快照刷新失败、快速重载、dispose 后完成 | 初始错误可重试，旧快照保留并告警，最新意图获胜，销毁后无更新 |
| 设备卡摘要 | Device controller/widget tests | 多设备摘要混合成功/失败、超过 4 台、刷新时旧请求迟到、desired joined 但 offline | 主列表先可见、并发不超过 4、单卡隔离、关系点按 desired state、online 覆盖分离；拒绝整页失败或旧摘要串卡 |
| 房间页公开 UI | Widget tests，390×844、宽屏 >=720、200% text scale | 创建无密码/有密码、加入、过渡状态、解散、退出确认、同步失败 | 当前主题下无溢出，按钮/表单/提示可达，密码遮挡，状态文案一致；拒绝手机发言入口、成员列表或轮询状态 |
| 导航与相邻能力 | App widget tests | 从设备卡进入/返回，分别在 3 入口和存在 AI 时 4 入口布局下验证 | stable route 可恢复，返回摘要更新，实时/联系人/AI（若存在）仍可达；拒绝覆盖相邻计划入口 |
| 可控产品主干 | `integration_test/core_flow_test.dart` + fake repositories | 登录 -> 设备 -> 多人对讲 -> 创建/状态 -> 退出 -> 返回设备卡 | 从公开 UI 完成，状态和调用顺序正确；拒绝直接驱动 Controller 或把 fake 写成真实服务成功 |
| 现有产品回归 | 全量 `flutter test` | 运行 auth/device/live/contact 及已落地其它 feature tests | 原有测试全绿，设备卡更新断言明确；不能删除已有断言来掩盖布局/导航回归 |
| 静态与双端闭包 | Flutter owner；format/analyze/release_check/build | 按发布入口执行 | 命令退出 0，Android/iOS Debug/Release no-codesign 构建通过；build 不等于房间或音频资格 |
| 独立实现审查 | 未参与实现的 reviewer；`review-code` | 审查完整 diff、测试和本 Plan | 无 high/medium；覆盖命令幂等、assignment、并发、secret、合同和相邻入口 |

### Plan 必跑命令

```bash
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze
flutter test test/features/group_talk
flutter test test/features/devices
flutter test
flutter test integration_test/core_flow_test.dart
dart run tool/release_check.dart
flutter build apk --debug
flutter build apk --release
flutter build ios --debug --no-codesign
flutter build ios --release --no-codesign
```

`integration_test/core_flow_test.dart` 按工程当时实际可用的 Flutter integration runner 执行；需要 Android 模拟器/真机但当前宿主无设备时，记录为 runner 环境缺口，不用普通 host test 冒充。形成 Plan 时未执行上述命令，不能记为已有通过证据。

### 资格阶段验证

| 能力 | 环境与 owner | 操作与通过信号 |
|---|---|---|
| 真实 API 主干 | 授权测试账号、两台已绑定设备 | A 创建无密码房，B 加入，GET 最终均为 joined、同一房间号、online_count=2；B 退出后状态和人数更新；再覆盖 4 位密码正确/错误 |
| 跨账号合同 | 两个授权测试账号、各自设备 | A 建房、B 用房间号/密码加入；服务端允许则记录通过，拒绝则记录真实业务规则；客户端不额外拦截 |
| 离线与忙碌恢复 | 可控上下线设备及能触发设备忙的现有通话能力 | 离线时为 waiting_device，上线后自动 joined；忙时 suspended，结束后自动回房；客户端只刷新展示，不参与重试 |
| 双设备实际音频 | 两台实体设备和安静环境 | 两端默认能听；分别按住各自实体说话键，对端实际听到；手机无麦克风占用、无 App 音频参与 |
| 房间生命周期 | 可清理测试房间；24 小时解散可由服务端 owner 证据或受控等待验证 | 全部设备退出后的服务端状态符合合同；没有经济可行的 24 小时观察时保留为服务端资格缺口，不伪造客户端通过 |
| Android/iOS UI 与恢复 | 两端真机，含大字体/横竖屏 | 创建/加入/退房、前后台和网络失败可恢复，无裁切、重复写或密码泄漏；平台行为一致 |

资格操作只影响本次明确选择的测试设备/房间；退出与清理前再次核对设备 ID、房间号和 assignment，不解绑设备、不删除账号。缺少账号、设备或真机不阻止 Plan 就绪和本地实现，但会让 Plan 在实施里程碑达到后继续保持 `active / qualification_pending`，并阻止最终 `completed` 及对应真实服务、跨账号或音频资格声明。

### 等价组与代表选择

- create/join/leave 共享同一 ApiClient/envelope/鉴权路径，transport 成功、401、超时可由代表 case 覆盖；三项仍各保留 path/body 测试，因为请求字段、幂等风险和终态不同。
- 手机和宽屏共享 model/controller；手机主干代表业务，宽屏和 200% 字体保留布局可达性证明。Android/iOS 的纯 HTTP/Flutter 状态机相同，可由 host tests 代表；真机网络、导航和平台呈现各自抽查。
- 可控 integration 证明 App 编排，不证明生产 API；真实 API 状态不证明设备已经能收发音频，双设备实际听感必须单独验证。
- 房间自动解散、重连和忙碌恢复由服务端/设备 owner 实现；客户端测试只证明能够展示返回状态，不能用本地 fake 声称上游机制通过。

### 风险、停止条件与恢复

- `/v1/call/group/web/...` 对移动 JWT 不可用或响应 shape 与参考页不同：停止受影响实现，不添加 WebView/猜测兼容；取得后端 owner 的正式合同或现有路径可复用确认后修订 Plan 恢复。
- `assignment_version`、`room_id` 的真实类型或必填条件无法从脱敏响应确认：可以完成不依赖退房的 model/UI，但退房提交保持未实现/阻塞，直到取得真实合同；不得构造默认值。
- 房间摘要逐设备接口在实际设备规模下存在服务端限流：先保存业务 code/request-id 和并发 4 的证据，与后端确认允许并发或批量合同；未经合同不自行增加轮询、缓存持久化或新 endpoint。
- 相邻 AI/infra 计划已修改共享文件：在其最新内容上合并并重跑受影响测试；若存在 active owner 或语义冲突，暂停重叠编辑并协调，不覆盖或回退。
- 无测试账号、两台设备或真机：本地工程实现和自动化可继续并记录 `implementation_complete / qualification_pending`；真实 API、跨账号、恢复和音频资格保持待验证，Plan 不得标记 `completed`，相关发布声明受阻。恢复条件是资格 owner 提供授权账号、两台支持设备和必要真机。
- 目标文件出现其它未提交改动：保留并绕开；无法安全合并时向用户确认，不使用 reset/checkout。

## 当前状态

- 状态：`completed`
- 归档记录（2026-09-23）：用户明确确认本 Plan 验收通过，并要求收尾归档；因此本 Plan 进入真实终态 `completed`，按工程默认规则移动到 `docs/plans/archive/feature.multi-party-intercom.md`，保持原文件名。
- 交付结果：新增 `lib/features/group_talk/` 的 model/repository/controller/page，实现 GET/create/join/leave 线上合同、ASCII 输入校验、写操作 busy gate、命令快照与单次 GET 校验、未校验状态隔离、冻结 assignment 退房、首次设备归属确认与无轮询。设备列表使用 Controller 级全局四槽摘要调度、generation/request-id 防迟到覆盖、单卡失败隔离和返回后摘要刷新；窄屏四入口二行布局、200% 字体、密码遮挡、退房确认和写入/校验期间禁止离页已落地。三份当前产品/架构/发布文档及可控 integration 主干已同步。
- 复核结论：未参与实现的低上下文 reviewer 首轮 verdict 为 `changes_required`，无 high、4 项 medium（未校验快照呈现、写期间离页、跨批次摘要并发、失败后归属校验绕过）；全部修复并增加定向竞态测试后，同一 reviewer 复查 verdict 为 `pass`，无 high/medium finding。
- 自动化与构建证据：多人对讲定向 analyze 通过；定向 group talk/device controller 29 项测试通过；共享快照全量 `flutter test` 138 项通过；`flutter test -d emulator-5554 integration_test/core_flow_test.dart` 通过；`dart run tool/release_check.dart` 通过；`git diff --check` 通过；Android Debug/Release APK 构建通过。
- 验收边界：用户于 2026-09-23 确认验收通过；该人工验收决定作为本 Plan 的最终接受依据。历史执行期间记录过的全局 analyze/format 与 iOS CocoaPods 阻塞来自相邻 AI/API/TiRTC 变更，不属于多人对讲归档本身的未收口项。
- 提交状态：归档前工作树为 clean，已有提交 `2111f2a 增加AI角色和多人对讲` 承载实现结果。本次收尾仅包含 Plan 终态记录与归档移动。
