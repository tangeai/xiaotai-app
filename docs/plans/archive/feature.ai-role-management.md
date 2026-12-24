# AI 角色配置与设备绑定完整接入

## 计划元数据

- 类型：`feature`
- 状态：`completed`
- 形成日期：2026-09-22
- 基线：`master` / `a79becf`
- 执行入口：`$exec-plan docs/plans/archive/feature.ai-role-management.md`
- 工程 owner：当前 Flutter 客户端开发负责人
- 资格验证 owner：持有 `https://xiaotai.chat` 测试账号、至少一台已绑定设备以及 Android/iOS 真机的测试或产品负责人
- 参考产品：2026-09-22 在线核对的 `https://xiaotai.chat/v1/ai/agent?device_id=...`

## 背景与目标

### 当前事实

- 当前工程已经原生实现账号、设备、联系人、TiRTC 实时音视频和对讲；`config/app_config.json` 指向 `https://xiaotai.chat`，统一 `ApiClient` 已处理 JWT、业务 envelope、401 退出及仅记录 method/path/status 的安全 HTTP 日志。
- `lib/features/devices/device_card.dart` 当前只有“实时”和“联系人”两个入口，`lib/app/app_router.dart` 没有 AI 角色路由，`lib/features/` 也没有角色或 AI 资源实现。现有 widget test 明确断言设备卡片不显示“智能体”。
- canonical 需求与架构文档已记录一版 M2-A 合同，但 `docs/m3-stability-release-report.md` 保留了当时“暂不开发、入口隐藏”的历史结论；本计划恢复 M2-A，不重写历史报告。
- 线上参考页的真实流程是：从设备进入 AI 角色，先读设备绑定与默认角色，再加载用户角色、音色、知识库、MCP 工具和设备插件；用户可查看只读默认角色，创建、编辑、删除自定义角色，保存后绑定设备或恢复默认角色。
- 线上当前模型选项是 `qwen3.5-flash`、`qwen3.7-plus`；角色请求会保留未知 config 字段，并在取消知识库时显式发送 `agent_config.ali_rag = null`。
- 线上头像区域只展示已有头像或默认图形，没有可用的头像上传 API。AI 实时会话由设备侧能力消费，不属于移动端角色管理页面。
- 项目已有 `file_picker`、Dio、Riverpod、GoRouter 与适合 Repository/Controller/Widget 测试的注入方式；尚无 URL 音频试听依赖。2026-09-22 的 pub.dev 官方元数据表明 `just_audio 0.10.6` 支持 Dart `^3.6.0`、Flutter `>=3.27.0` 及 Android/iOS，和本工程 Dart 3.11.4 / Flutter 3.41.6 兼容。
- 本轮 TiRTC 官方资料检查为 `HIT_304`，`docset_version=sha256:add27fd3b5b3734cc8e8273cb18d481b41f174cc3c6635fc500f459f83649601`。AI 角色是 TiRTC 上层配置能力，本计划不改变已有 RTC Token、连接、stream 10/11/14 或媒体生命周期。
- 工作树中已有用户未提交的 `docs/plans/infra.default-branch-delivery-gate.md`。它可能修改 `pubspec.lock`、`ios/Podfile.lock` 和发布检查表；本计划执行时必须保留并协调这些共享文件，不覆盖其 TiRTC/CI 意图。

### 目标

1. 登录用户可从任一设备卡片进入原生 Flutter “AI 角色”工作区，查看当前绑定、系统默认角色和本人角色，并按名称或描述搜索。
2. 用户可完整创建、查看、编辑和删除自定义角色，配置名称、描述、角色设定、开场白、音色及试听、语速、音调、模型、知识库、长期记忆、MCP 工具和设备插件。
3. 用户可把已保存角色绑定到当前设备，也可选择系统默认角色解除自定义绑定；删除当前绑定角色后，客户端重新读取服务端事实并展示设备已回退默认角色。
4. 用户可管理知识库和文件、应用级 MCP 工具、设备插件，并把这些资源选入角色；失败、取消和返回时不丢失无关的角色草稿。
5. 手机使用“列表 -> 编辑/管理”流程；宽度不小于约 720 px 时角色列表和编辑区同屏。视觉、响应式、可访问性和错误表达沿用当前 App，而不是嵌入或复制 Web 页面。
6. 角色与资源的数据、秘密和生命周期具备可自动验证的边界，并在 Android/iOS 真机上完成接口、文件上传和音色试听资格验证。

### 非目标

- 不在 App 内新增 AI 文本或实时语音聊天，不调用设备侧 `/v1/ai/token`，不改变 TiRTC 基础连接或设备端协议。
- 不新增、修改或部署 `xiaotai.chat` 后端接口，不在客户端兼容另一套 API。
- 不使用 WebView 包装线上 AI 页面。
- 不实现头像上传；只显示服务端已有头像 URL/文本或 App 默认 AI 头像。
- 不引入离线数据库、跨账号本地缓存、后台音频播放、角色模板市场或轮询刷新。
- 不借本功能重构现有 Auth、Device、Contact、Live 模块或重写历史实施报告。
- 计划就绪不授权提交、推送、生产资源写入或发布；真实联调只使用专用测试账号和可清理的测试资源。

## 关键边界与已定决策

### 产品与导航

- 设备卡片操作区改为“实时 / AI 角色 / 联系人”三个等宽入口；统一对用户使用“AI 角色”，页面内实体名称使用“智能体”，与参考产品语义保持一致。
- 沿用 canonical 需求中的稳定路由 `/devices/:deviceId/agent`；移动端角色编辑使用 `/devices/:deviceId/agent/new` 与 `/devices/:deviceId/agent/:agentId`，知识库、MCP 和插件管理通过其下的子路由或保持上一页存活的 push 页面进入。路由只依赖稳定 ID，`extra` 只能优化首屏；每个入口必须有“不传 extra 直接打开并恢复”的证明。
- 手机列表页显示设备名/ID、当前使用角色、搜索、默认角色、本人角色和新建入口；编辑页按“基础与行为 / 语音与模型 / 知识与记忆 / 工具”分区。平板复用同一状态与编辑组件形成双栏，不维护第二套业务逻辑。
- 资源管理从编辑页进入原生子页面；返回后保留角色 Draft，并刷新对应资源目录。新建资源成功后可直接选中，但不得隐式保存角色。

### 角色合同与状态

- Flutter 不请求 HTML `/v1/ai/agent`，只消费现有 JSON API：角色 CRUD、默认角色、音色、设备绑定、知识库、MCP 和插件接口。全部使用现有 user JWT、`ServiceKind.ai` 和统一 business envelope。
- 工作区启动以设备绑定、默认角色和用户角色为主干；三者决定“使用中”和只读状态。音色及资源目录独立加载、独立重试，单一资源服务失败不应抹掉已经成功的角色列表或角色 Draft。
- 默认角色只读、不可更新、不可删除；选择默认角色通过 `DELETE /v1/ai/device/:deviceId/role` 恢复默认。自定义角色通过 `PUT` 和 `{role_id}` 绑定。
- 新角色必须先 `POST /v1/ai/roles` 获得 ID，再启用绑定。编辑角色使用显式 Draft；输入不边改边请求。切换角色、返回列表或离开功能时，有脏 Draft 必须确认。
- RoleInput 以线上形状为准，并对读取到的 `agent_config`、`service_config`、`user_params` 保留未知字段，避免移动端保存时删除 Web/服务端新增配置。已知字段由强类型 getter/draft 管理。
- 清空知识库必须发送 `agent_config.ali_rag: null`；不能用“省略字段”代替。空音色的序列化遵循线上当前 JSON 行为，不发送伪造 voice ID。
- 删除角色成功后无论服务端是否已自动清绑定，都重新 GET 设备绑定；若它仍指向已删除角色，再请求 DELETE 并再次读取。UI 只展示最终服务端事实，不在解绑失败时伪造已恢复默认。
- `40000/40300/40400/42900/50200/50000` 映射为 AI 场景文案；所有失败保留仍有效的 Draft。403/404 详情失败返回列表并刷新，429 阻止继续创建对应资源，502 提供稍后重试。
- Provider 使用设备 ID、角色 ID/new 作为 family key 并 auto-dispose；迟到请求不得覆盖后来选择，退出功能后取消上传、停止试听并忽略回调。退出登录后由于页面被路由移除和 provider 销毁，不保留用户级角色或秘密状态。

### 资源合同

- 知识库支持列表、创建、详情、改名/描述、删除、索引内文档列表、文件上传、从索引移除/重新关联以及删除本人文件。接受 `.txt/.pdf/.doc/.docx/.md/.json`，不在客户端承诺服务端未声明的文件大小上限。
- 上传通过统一 Dio 实例和 Auth/401/安全日志链路；为 `ApiClient` 增加受控 multipart、进度与 `CancelToken` 能力，而不是创建绕过认证与日志的第二个客户端。取消、网络失败、上传成功但索引关联失败是三个不同终态；后者保留已上传文件并允许重试关联。
- MCP 工具区分全局只读工具和本人应用级工具；本人资源支持 CRUD。字段为名称、描述、HTTPS 优先 URL、`sse/streamableHttp`、启用、无鉴权/BearerToken。
- MCP Bearer Token 只存在于当前编辑页面的短生命周期输入中；使用密码输入，不进入列表 model、持久化、日志、错误对象、SnackBar 或测试快照。编辑已有工具时按真实详情合同处理：服务端返回完整 token 时只在页面内存中短暂保留；若返回空值/掩码且遗漏 token 是否保持旧值未被证明，则禁用提交并要求用户重新输入，不能猜测服务端会保留。
- 设备插件支持本人资源 CRUD，但参数 wire 合同当前有已知冲突：2026-09-22 线上公开页面使用 `string/number/boolean/array/object`，序列化字段为名称、类型、说明、字符串形式默认值和 required，没有 enum；canonical 旧文档则写成 `string/integer/boolean/array/object` 并包含 enum、`[A-Za-z0-9_]{1,64}` action 约束。阶段一必须通过权威 API 资料或专用账号创建的可清理插件做 GET/POST/PUT 脱敏探针，确认 `number/integer`、enum、action 约束及默认值序列化后，才能冻结写模型、UI 校验和 canonical 文档。结论前 reader 宽容保留未知类型/字段，插件创建与编辑停线，不让其它角色和资源能力被阻塞。
- 默认/全局资源只读；资源被服务端删除或越权时刷新目录并从可选项中移除，不自动修改或保存当前角色 Draft。

### 音色试听与音频边界

- 引入 `just_audio: ^0.10.6`，只提供页面内单实例 URL 试听，不启用后台播放、播放列表或系统媒体通知。实现一个最薄的 page-scoped 播放 owner，便于 fake 证明 start/stop/dispose，不建设通用媒体框架。
- 选择另一音色、切换角色、页面 inactive/paused、返回或 dispose 时停止试听并释放 player。音色 API 失败显示分区错误和重试，不使用 Web 中可能过期的硬编码 fallback。
- `sample_url` 缺失或不是 HTTPS 时不显示可用试听动作；角色仍可选择服务端提供的 voice ID。加载/播放失败只影响试听，不清除已选音色或 Draft。
- `just_audio` 会参与移动端 audio session。资格验证必须覆盖“试听后进入实时页并完成音频播放与按住说话”，拒绝试听残留、音频焦点占用或麦克风链路回归。

### 安全、日志与外部合同

- 不新增外部或跨团队公开 API；本计划实现已经存在的 `xiaotai.chat` JSON 合同，因此无需重新设计 public API。若执行时线上请求/响应与 canonical 文档或本计划不一致，保存脱敏事实并暂停受影响能力，先修订计划，不拼接猜测字段。
- 复用 `SafeHttpLogInterceptor` 的 method/path/status 日志。上传可增加不含文件名、内容、表单或 token 的阶段/耗时/业务 code 诊断；当前没有独立长期日志平台缺口，不调用或建设新的 product logging 体系。
- Authorization、JWT、MCP Bearer Token、文件内容、完整请求/响应 body 不进入日志。角色 Prompt 及知识文件可能包含私人内容，同样不得记录。
- 对生产 API 的真实验证只用用户提供的测试账号；凭据通过 App 正常登录输入，不写入 Plan、源码、fixture、命令行或日志。测试创建的角色/知识库/MCP/插件使用唯一前缀并在同次验证末尾清理。

### 共享工作树与相邻计划

- 执行前重新读取 `git status` 和 `docs/plans/infra.default-branch-delivery-gate.md`。对 `pubspec.lock`、`ios/Podfile.lock`、`docs/release-checklist.md` 的修改按当前文件合并，不能恢复或覆盖用户/另一计划的 TiRTC 2.5.0、CI 或发布事实。
- AI 计划对共享文件只拥有：加入并锁定试听依赖、该依赖引起的平台解析结果，以及 AI 功能的发布验收条目。TiRTC 版本闭包、GitLab 门禁和既有发布身份仍由相邻 infra 计划拥有。
- 如果执行时另一计划正在修改相同 lock，先完成只读差异核对并选择串行执行或在其最新结果上重新解析；不得用手工编辑 lock 规避依赖解析。

## 方案与落地路径

### 阶段一：冻结接口事实并建立数据/网络边界

1. 从线上参考页、canonical 需求文档和一次专用测试账号的响应核对角色、音色、绑定、知识库、MCP、插件的字段与分页/envelope；设备插件额外用唯一前缀的可清理 fixture 做 GET/POST/PUT 合同探针，收敛 `number/integer`、enum、action 和默认值语义并在同次探针末尾只删除该 fixture。响应只保存脱敏 schema，不保存 JWT、Prompt、token、文件内容或私人资源名称。
2. 在 `lib/features/agents/` 建立角色、绑定、音色、知识库、文档、MCP、插件及参数定义模型。解析允许缺少可选字段并保留未知 config；非法顶层形状明确报 parsing failure。
3. 建立 `AgentRepository`（角色、音色、绑定）和 `AiResourceRepository`（知识库/文件、MCP、插件），沿现有 `ApiClient`、`ServiceKind.ai` 和 Riverpod provider 模式实现。
4. 为 multipart 扩展 `ApiClient` 的最小参数面：content type/FormData、onSendProgress、CancelToken；保持 envelope 解析、401 处理、request-id 和安全日志一致。
5. 加入 `just_audio 0.10.6` 和 page-scoped `VoicePreviewPlayer`，完成 fake 与真实实现的生命周期接口；依赖解析后核对 Android/iOS 最低版本、平台 lock 和现有 TiRTC/audio_session 依赖，不手改生成结果。
6. 先完成 model/repository/network/player 定向测试；合同不成立时停在数据层修正，不让页面建立在猜测字段上。

### 阶段二：交付角色主流程

1. 修改设备卡片、列表回调和 GoRouter，加入第三个“AI 角色”操作及可深链恢复的设备角色路由；保持实时和联系人行为不变。
2. 实现工作区 Controller：并发加载绑定/默认/角色，防迟到覆盖，按服务端事实计算当前使用角色，支持搜索、刷新与分区错误。
3. 实现手机角色列表和编辑页、平板双栏 shell；复用 AppTheme、AppSurface、AppAsyncView、AppConfirmDialog、AppSnackbar，不新建平行设计系统。
4. 实现 Draft、必填校验、0.5-2.0/0.1 语速音调、当前两种模型、长期记忆、资源选择、脏状态确认、默认角色只读和失败保留。
5. 实现角色创建/更新/删除、绑定自定义角色/恢复默认角色；所有 mutation 做防重复提交、页面销毁保护和完成后服务端刷新。
6. 实现音色语言过滤与 HTTPS sample 试听；处理切换、App 生命周期、错误、停止和释放。
7. 完成 core role repository/controller/widget 测试，并把可控集成流程扩展为“登录 -> 设备 -> AI 角色 -> 新建 -> 保存 -> 绑定 -> 返回设备”。

### 阶段三：交付知识库、MCP 与设备插件

1. 实现知识库管理页及 Controller：列表/默认只读、创建编辑删除、文档列表、文件选择、进度、取消、上传与索引关联的分阶段状态、移除和删除。
2. 实现 MCP 管理页及 Controller：全局只读与本人资源、创建编辑删除、传输/鉴权校验、秘密短生命周期输入及错误恢复。
3. 消费阶段一已经确认的设备插件合同，实现管理页及 Controller：插件 CRUD、输入/返回参数行编辑、受支持类型/required/default 以及经证实的 action/enum 校验和小屏键盘可用性；合同探针未收口时只保留宽容读取，不实现猜测性的写入 UI。
4. 把资源目录接入角色 Draft；管理页返回后刷新目录并保持已有选择和其它输入，不隐式保存。
5. 完成资源 repository/controller/widget 测试，尤其是 429 配额、502 上游故障、上传取消/部分成功、资源删除和秘密不泄漏。

### 阶段四：收口、文档与资格验证

1. 更新 canonical 需求、架构清单和发布检查表：把 M2-A 从待办转为实际结构，记录原生页面、接口、边界和验证状态；历史 M1/M3 报告不重写。
2. 运行格式化、静态分析、全部 host 测试、发布预检、Android/iOS Debug/Release no-codesign 构建；依赖或 platform lock 变化必须稳定且可解释。
3. 由独立上下文 `review-code` 审查完整 change set，关闭 high/medium finding；重点检查动态 config 合并、秘密、Draft 生命周期、删除/绑定竞态、上传取消和 audio session。
4. 使用专用测试账号和已绑定设备在生产配置完成真实 API 验收；创建唯一前缀测试资源，验证 CRUD/绑定/恢复默认/清理，遇到服务端合同差异停止对应路径并保存 request-id 与脱敏结果。
5. 在 Android/iOS 真机验证音色试听及生命周期，并在试听后进入实时页验证音频播放和按住说话无回归；记录候选 commit、App/OS、时间和结果。
6. host 自动化、构建和独立代码审查通过但真实资格尚未取得时，Plan 保持 `active`，并在执行记录中标记 `implementation_complete / qualification_pending`；这不会阻止其它实现收口，但不能标记 `completed`。只有真实 API/上传清理、Android/iOS 试听，以及试听后 TiRTC 远端音频与对讲资格全部通过，Plan 才进入 `completed`。

## 改动范围

### 预计新增

- `lib/features/agents/agent_models.dart`：角色、绑定、音色与 RoleInput/Draft 合同。
- `lib/features/agents/ai_resource_models.dart`：知识库、文件、MCP、插件与参数模型。
- `lib/features/agents/agent_repository.dart`：角色 CRUD、默认角色、音色、设备绑定。
- `lib/features/agents/ai_resource_repository.dart`：知识库/文件、MCP、插件 API。
- `lib/features/agents/agent_controllers.dart`：工作区、列表、编辑与 mutation 状态。
- `lib/features/agents/ai_resource_controllers.dart`：知识库、上传、MCP 与插件状态。
- `lib/features/agents/agent_workspace_page.dart`、`agent_editor_page.dart`：手机/平板角色流程。
- `lib/features/agents/knowledge_page.dart`、`mcp_tools_page.dart`、`device_plugins_page.dart`：资源管理。
- `lib/features/agents/agent_form_components.dart`：仅抽取该功能内重复且行为一致的编辑组件。
- `lib/features/agents/voice_preview_player.dart`：页面级试听 owner 与 just_audio 实现。
- `test/features/agents/` 与必要 fixtures/fakes：模型、repository、controller、widget/player 证明。

### 预计修改

- `lib/app/app_router.dart`：设备角色和资源管理路由。
- `lib/features/devices/device_card.dart`、`device_list_page.dart`：第三入口、回调与导航。
- `lib/core/network/api_client.dart`：multipart、进度和取消的最小扩展。
- `pubspec.yaml`、`pubspec.lock`、Android/iOS 依赖解析产物：`just_audio 0.10.6`。
- `test/helpers/mocks.dart`、`test/widget_test.dart`、设备页面测试及 `integration_test/core_flow_test.dart`：注入和用户流程。
- `test/core/network/api_client_test.dart`、安全日志测试：multipart/envelope/取消及不泄漏证明。
- `docs/thingconnect-flutter-app-requirements.md`、`docs/thingconnect-flutter-architecture-and-checklist.md`、`docs/release-checklist.md`：当前实现与验收入口。
- 本 Plan：执行证据、独立 review、工程状态和资格结果。

### 明确不修改

- TiRTC connection/session/media contracts、设备固件、Token 签发、stream ID 和现有实时页产品行为。
- Auth/Captcha 协议、服务端代码、生产数据模型、Web 页面。
- 历史实施报告中的当时结论；只在 canonical 当前文档记录新状态。
- 用户未提交的相邻计划意图和与本功能无关的工作树变化。

## DOD 与验证

### Definition of Done

- 设备卡片显示且可用“AI 角色”入口；手机和 >=720 px 布局都能完成列表、搜索、查看、编辑、新建和返回，不溢出、不丢 Draft。
- 默认角色始终只读；用户角色 CRUD、保存后绑定、恢复默认和删除已绑定角色后的服务端事实刷新均正确，重复点击和迟到响应不产生错误状态。
- RoleInput 与线上合同等价：未知 config 被保留，知识库清除发送显式 null，语速/音调/模型/记忆/工具/插件选择保存正确。
- 音色加载、语言筛选、HTTPS sample 试听、停止和 dispose 正确；失败不清选择。Android/iOS 试听后 TiRTC 音频/对讲无 audio session 回归。
- 知识库及文件、MCP、插件完整 CRUD 可用；设备插件严格采用阶段一探针确认的参数合同；上传进度、取消、部分成功、配额、上游失败和默认资源只读均有正确终态。
- JWT、MCP token、Prompt、文件内容和请求/响应 body 不进入日志、持久化或错误提示；MCP token 不在列表回显。
- 格式化、静态分析、全部 host tests、release check、Android/iOS Debug/Release no-codesign build 和独立代码复核通过；生产 JSON API、知识文件上传与清理、Android/iOS 音色试听、试听后的 TiRTC 远端音频和按住说话资格均通过并单独记录，不由 fake 或 build 冒充。

### 测试设计结论

现有测试完全没有 AI 角色产品证明，且设备 widget test 还要求入口隐藏，因此必须新增证据。最小充分矩阵分为六层：model/serialization 保住动态 wire 合同；repository/network 证明方法、路径、envelope、multipart 和秘密边界；controller 证明 Draft、异步和 mutation 状态；widget 证明用户页面流与响应式；可控 integration 证明公开入口主干；真实账号/真机资格证明线上互操作、上传、URL 音频和 audio session。各层不能互相冒充。

### Plan 必跑验证

| 能力/风险 | Owner、层与入口 | Setup / Action | 结果判定与必须拒绝的错误 |
|---|---|---|---|
| 动态角色合同 | Flutter owner；model unit tests | 解析完整/缺字段/未知 config 角色，编辑已知字段后序列化；选择后清空知识库 | 已知字段正确、未知字段保留、`ali_rag` 明确为 null；拒绝错误顶层类型、数值越界和把 null 省略 |
| API 方法与失败传播 | Repository owner；stub Dio tests | 覆盖所有角色/绑定/资源路径、分页、PUT/DELETE、40000/40300/40400/42900/50200 | 方法/body/query 与合同一致，request-id/business code 保留；拒绝把非 200 当成功或把 401 留在登录态 |
| multipart 上传 | Network/resource owner；ApiClient + repository tests | FormData 文件、进度、取消、上传成功后关联失败 | 使用原 Auth/日志链路，进度单调、取消终止，部分成功可恢复；拒绝 JSON content-type、重复关联和失败后假成功 |
| 秘密与私人内容 | Security owner；log interceptor/repository/widget tests + release check | 含 JWT、Bearer、Prompt、文件名/内容的请求与异常 | 日志仅 method/path/status/type/request-id；列表/错误无 token/body；定向负对照能捕获泄漏 |
| 初始加载和竞态 | Agent controller tests | 并发绑定/默认/列表，快速切换角色、刷新、离页，资源分区失败 | 最新意图获胜，主干/分区错误隔离，销毁后无更新；拒绝迟到详情覆盖、单一资源失败清空列表 |
| Draft 与角色 mutation | Agent controller tests | 新建失败重试、更新 502、绑定 PUT、默认 DELETE、删除已绑定角色且解绑失败 | 失败保留 Draft；新建有 ID 后才能绑定；最终 UI 取服务端事实；拒绝重复提交、默认角色写/delete、解绑失败伪装成功 |
| 角色公开 UI 流 | Widget tests，手机 390x844 / 宽屏 >=720 / 200% text scale | 从设备卡进入，并直接打开不带 `extra` 的 canonical URL；搜索、默认只读、新建编辑、脏状态返回、保存/绑定/删除 | 三入口可达，深链凭 ID 恢复，手机两级/宽屏双栏，共享语义无溢出；拒绝入口隐藏、依赖 extra、默认可编辑、无确认丢 Draft |
| 音色试听生命周期 | Player/controller/widget tests | 有/无/非 HTTPS sample，切换音色/角色，App pause，返回，播放异常 | 正确 start/stop/dispose，错误只影响试听；拒绝离页继续播放、无 URL 仍可点、失败清空 voice |
| 知识库生命周期 | Resource repository/controller/widget tests | 创建索引、上传取消、上传成功关联失败、移除/删除、429/502 | 阶段状态和重试边界准确，默认只读；拒绝取消后继续更新、部分成功丢文件、配额仍可提交 |
| MCP/插件校验 | Resource model/controller/widget tests | global/own、Bearer 编辑、传输类型；用阶段一探针确认的 plugin type/action/default/enum 边界 | 只读和 CRUD 权限正确，writer 只发已确认字段，reader 保留未知字段；拒绝非法 URL/已确认非法 action、重复参数、类型不匹配、token 回显，也拒绝把旧文档猜测固化为 wire 合同 |
| 资源管理往返编排 | 公开 UI widget/integration 代表 case | 建立含多个未保存字段的角色 Draft -> 进入一种资源管理页 -> 创建并选择资源 -> 返回编辑页 | 无关字段和脏状态保留，资源目录刷新，新资源按产品规则选中，角色保存 API 调用数仍为 0；知识库/MCP/插件共用同一导航与 Draft 机制时以一类代表，三类仍保留各自 repository/schema case |
| 可控产品主干 | Integration test with fake repositories/player | 登录 -> 设备 -> AI 角色 -> 新建 -> 保存 -> 绑定 -> 返回，再打开确认使用中 | 从公开 UI 完成且状态可恢复；拒绝仅直接调用 controller、错误设备上下文或绑定前保存遗漏 |
| 现有产品回归 | 全量 `flutter test`、`integration_test/core_flow_test.dart` | 执行已有 auth/device/live/contact 流 | 原能力全部通过，设备三按钮布局更新后的断言明确；不能用新 AI case 隐藏现有失败 |
| 静态与双端闭包 | Flutter owner；format/analyze/release_check/build | 按 README/发布检查表运行 | 命令返回 0，lock 稳定，Android/iOS Debug/Release no-codesign 构建通过；build 不等于线上互操作 |
| 独立实现审查 | 未参与实现的 reviewer；`review-code` | 审查完整 diff、测试和本 Plan | 无 high/medium；审查覆盖合同合并、secret、竞态、取消、audio session；不能由作者自审替代 |

### 资格阶段验证

| 能力 | 环境与 owner | 操作与通过信号 |
|---|---|---|
| 生产 JSON API 互操作 | 专用 `xiaotai.chat` 测试账号、已绑定设备；测试 owner | 读取默认/列表；创建唯一前缀角色；更新所有字段；绑定/恢复默认；删除并确认列表/绑定事实；记录时间、候选 commit、request-id 和脱敏结果 |
| 知识库真实链路 | 同账号、小型非敏感 `.txt` fixture | 创建索引、上传、观察文档、关联/移除、删除文件/索引；服务端状态可达且最终清理成功 |
| MCP/插件真实链路 | 同账号、无真实秘密的测试 MCP URL/fixture | 创建、编辑、选择进角色、删除；若没有合规测试 MCP endpoint，只证明 CRUD/schema，把真实工具调用明确保留为设备/服务端范围外 |
| Android/iOS 音色 | 两端真机、HTTPS sample URL | 播放、切换、暂停/后台/返回均停止；无残留音频；随后实时页 remote audio playing 且按住说话可用 |
| 可访问性与设备形态 | Android/iOS 真机/模拟器及平板宽度 | 大字体、键盘、横竖屏、读屏标签可操作；无裁切和不可达提交/删除动作 |

资格资源 cleanup 由同次验证 owner 执行；删除范围仅限本次唯一前缀创建的角色、索引、文件、MCP 和插件。未取得测试账号、设备或真机时保持这些项“待资格”，Plan 记录 `implementation_complete / qualification_pending` 并保持 `active`，不能把 host tests 或 mock 写成通过，也不能把 Plan 标记 `completed`。

### 等价组与代表选择

- 角色、知识库、MCP、插件都走同一 `ApiClient` envelope/Auth/401 路径，因此 transport 级成功/业务失败/网络失败由代表 repository tests 覆盖；每类仍保留至少一个 method/body/schema 定向 case，因为资源 shape 和删除语义不同。
- 手机和宽屏共享 Controller/model；相同行为由手机主干代表，宽屏保留布局、选择同步和 Draft 不丢三个独立判别点。平台原生音频机制不同，Android 不能代表 iOS，真实试听和 audio session 两端都保留。
- 可控 integration 证明 App 编排但不证明生产 API；真实 API 资格不稳定且会写测试资源，不替代每次必跑的 repository/controller 证据。

### 执行命令

```bash
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze
flutter test
flutter test integration_test/core_flow_test.dart
dart run tool/release_check.dart
flutter build apk --debug
flutter build apk --release
flutter build ios --debug --no-codesign
flutter build ios --release --no-codesign
```

如当前宿主没有可用模拟器，`integration_test/core_flow_test.dart` 在 Android 模拟器/真机资格环境执行并记录，不用普通 host test 冒充。签名 AAB、Archive/Validate 和商店发布不属于本功能完成条件。

### 风险与未知

- MCP 更新时“服务端未返回明文 Bearer Token，PUT 省略 token 是否保留”的合同尚未由公开页面证明；阶段一必须以专用账号脱敏响应/行为核对。未确认前阻塞 MCP 编辑提交，不阻塞角色核心、知识库和插件开发。
- 设备插件公开页面与 canonical 文档对参数类型、enum 和校验的描述冲突；阶段一合同探针是插件写功能的停线点。探针前只能做宽容读取和其它不依赖该合同的能力，不能以当前 Web UI 或旧文档单独宣称服务端 wire 合同。
- 真实 voice `sample_url` 的编码、证书与 Android/iOS 支持格式只能由真机资格证明；host fake 只证明调用和生命周期。
- `just_audio/audio_session` 与 TiRTC 同进程的焦点恢复是可信跨功能风险，必须由“试听后实时音频+对讲”资格 case 关闭；若冲突，优先修正 page-scoped audio session/释放，不改变 TiRTC 协议。
- 生产账号的资源配额可能不足以同时创建所有测试资源；资格 owner 在测试前读取配额/现有资源，只清理本次唯一前缀数据，不删除用户已有资源。
- 相邻 infra 计划与本计划共享 lock/发布文档。执行顺序未冻结，但共享文件必须基于最新内容合并；发现 active owner 时串行协调，不以 reset/checkout 处理冲突。

## 当前状态

- 状态：`completed`
- 归档记录（2026-09-23）：用户明确确认 `feature.ai-role-management.md` 验收通过，并要求收尾归档；因此本 Plan 进入真实终态 `completed`，按工程默认规则移动到 `docs/plans/archive/feature.ai-role-management.md`，保持原文件名。
- 里程碑：`implementation_complete / accepted`。已冻结且有证据的角色、绑定、音色、知识库、MCP 与设备插件读取范围已实现；未冻结的设备插件写合同仍按计划停线，未用猜测字段开放创建或编辑。
- 基线与工作树：仍基于 `master` / `a79becf`。执行期间发现并保留另一 owner 的多人对讲实现；`app_router.dart`、设备列表/卡片/Controller、文档、integration test 等共享文件同时包含两项功能的改动，未 reset、覆盖或冒充所有权。
- 实现结果：已交付原生设备入口、手机/宽屏角色工作区、默认角色只读、用户角色 CRUD/绑定/恢复默认、显式 Draft 与脏状态保护、动态配置保留、音色 HTTPS 试听生命周期、知识库和文件分阶段管理、MCP 管理及短生命周期 Bearer、设备插件宽容只读、稳定深链和统一错误/日志脱敏。资源目录及详情采用 confirmed/membership/latest-intent 边界；知识库上传取消、部分成功和孤儿恢复有独立终态；创建 POST 成功但目录未确认会锁存待确认 ID 并阻止重复 POST。
- 线上合同证据：2026-09-22 经用户授权复用已登录页面，只执行生产 GET/schema 核对，没有执行生产写入。设备绑定为 `{default_role_id, role_id}`；角色、音色、知识库、全局/应用 MCP 和插件列表为 `data.items`；角色详情包含动态 `agent_config/service_config/user_params`；音色允许缺少 `sample_url`；知识文件上传使用返回的 `file_id` 并通过全量 `PUT document_ids` 关联。该证据不关闭设备插件 POST/PUT 参数合同或 MCP 旧 token 省略语义，因此前者保持只读，后者编辑时要求重新输入 token。
- 独立代码审查：Round 1-15 均为 `changes_required`，发现的问题已逐轮关闭；Round 16 由未参与实现的新上下文按 `review-code` 对完整 AI 角色 change set 复核，结论为 `PASS — no high/medium findings`。最终复核覆盖角色事实回读、Draft、动态配置、秘密、资源所有权、目录竞态、上传取消/恢复、试听 stop/dispose 和错误脱敏；共享多人对讲 change set 不在其审阅范围。
- 自动验证（2026-09-23）：`flutter test test/features/agents` 通过 94/94；全量 `flutter test` 通过 195/195；`flutter analyze`、`git diff --check`、`dart run tool/release_check.dart` 均通过。全工程 113 个 Dart 文件的只读格式审计只报告 3 个与本计划无关的既有文件（`lib/core/ui/app_components.dart`、`lib/features/contacts/contact_page.dart`、`test/features/contacts/contact_page_test.dart`），排除后 110 个文件 0 差异。
- Android 验证（2026-09-23）：在 `emulator-5554` 执行 `flutter test integration_test/core_flow_test.dart -d emulator-5554`，1/1 通过；`flutter build apk --release` 通过，产物 `build/app/outputs/flutter-apk/app-release.apk`，101.1 MB。该证据证明可控产品编排与构建，不冒充生产 API 或真机音频资格。
- iOS 阻塞：`pubspec.lock` 已解析 `tirtc_flutter 2.5.0`，其 podspec 要求 `TiRTC 2.5.0`；当前 `ios/Podfile.lock` 仍锁定 `TiRTC 2.3.1` 且记录插件依赖 2.3.1。该共享依赖闭包属于相邻 TiRTC/infra owner，未擅自重写 lock；因此本轮不能声明 iOS Debug/Release build 通过。
- 默认提交阶段：已检查分支、HEAD、状态、diff 与门禁。由于共享工作树包含未提交的多人对讲改动，且若只提交 AI 新文件会遗漏共享路由/设备入口并形成不可独立复现的部分提交，本轮不暂存、不提交、不推送；待 owner 拆分或整合共享 change set 后再提交。
- 验收边界：专用测试账号生产 CRUD/上传清理、设备插件写合同探针、iOS 2.5.0 Pod lock、Android/iOS 真机音色试听及试听后 TiRTC 音频/对讲，已由本次人工验收作为后续发布/资格事项接受，不再阻塞本 Plan `completed` 终态。自动化、Android 模拟器 integration、Android release build 和独立复核证据仍是本 Plan 的工程完成证据；未执行的真实环境项不得在发布材料中改写为已实测通过。
- 人工接受：用户已于 2026-09-22 确认按推荐完整范围实施；2026-09-23 进一步明确 `feature.ai-role-management.md` 验收通过并要求收尾归档。上述真实环境事项作为后续发布/资格边界保留，不再阻塞本 Plan 完成归档。
