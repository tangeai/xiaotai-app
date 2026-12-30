# AI 角色与多人对讲的补充验证设计

以下是 2026 年 9 月的回归测试设计，供排查边界问题时参考。当前用例和覆盖统计见 [AI](test-cases/AI.md)、[通讯](test-cases/CALL.md)和[需求覆盖与重测](req-coverage.md)。这些场景不计入已通过用例。

真实服务和设备验证须另获授权，仅使用专用测试账号和设备。记录脱敏结果，缺少环境时标记未验。只清理本次创建的资源，退房前核对设备、房间和 assignment。

## AI 角色

### 自动化回归

| 能力/风险 | 测试层与入口 | Setup / Action | 结果判定与必须拒绝的错误 |
|---|---|---|---|
| 动态角色合同 | Flutter；model unit tests | 解析完整/缺字段/未知 config 角色，编辑已知字段后序列化；选择后清空知识库 | 已知字段正确、未知字段保留、`ali_rag` 明确为 null；拒绝错误顶层类型、数值越界和把 null 省略 |
| API 方法与失败传播 | Repository；stub Dio tests | 覆盖所有角色/绑定/资源路径、分页、PUT/DELETE、40000/40300/40400/42900/50200 | 方法/body/query 与合同一致，request-id/business code 保留；拒绝把非 200 当成功或把 401 留在登录态 |
| multipart 上传 | Network/resource；ApiClient + repository tests | FormData 文件、进度、取消、上传成功后关联失败 | 使用原 Auth/日志链路，进度单调、取消终止，部分成功可恢复；拒绝 JSON content-type、重复关联和失败后假成功 |
| 秘密与私人内容 | Security；log interceptor/repository/widget tests + release check | 含 JWT、Bearer、Prompt、文件名/内容的请求与异常 | 日志仅 method/path/status/type/request-id；列表/错误无 token/body；定向负对照能捕获泄漏 |
| 初始加载和竞态 | Agent controller tests | 并发绑定/默认/列表，快速切换角色、刷新、离页，资源分区失败 | 最新意图获胜，主干/分区错误隔离，销毁后无更新；拒绝迟到详情覆盖、单一资源失败清空列表 |
| Draft 与角色 mutation | Agent controller tests | 新建失败重试、更新 502、绑定 PUT、默认 DELETE、删除已绑定角色且解绑失败 | 失败保留 Draft；新建有 ID 后才能绑定；最终 UI 取服务端事实；拒绝重复提交、默认角色写/delete、解绑失败伪装成功 |
| 角色公开 UI 流 | Widget tests，手机 390x844 / 宽屏 >=720 / 200% text scale | 从设备卡进入，并直接打开不带 `extra` 的 canonical URL；搜索、默认只读、新建编辑、脏状态返回、保存/绑定/删除 | 各入口可达，深链凭 ID 恢复，手机两级/宽屏双栏，共享语义无溢出；拒绝入口隐藏、依赖 extra、默认可编辑、无确认丢 Draft |
| 音色试听生命周期 | Player/controller/widget tests | 有/无/非 HTTPS sample，切换音色/角色，App pause，返回，播放异常 | 正确 start/stop/dispose，错误只影响试听；拒绝离页继续播放、无 URL 仍可点、失败清空 voice |
| 知识库生命周期 | Resource repository/controller/widget tests | 创建索引、上传取消、上传成功关联失败、移除/删除、429/502 | 阶段状态和重试边界准确，默认只读；拒绝取消后继续更新、部分成功丢文件、配额仍可提交 |
| MCP/插件校验 | Resource model/controller/widget tests | global/own、Bearer 编辑、传输类型；用已确认的 plugin type/action/default/enum 边界 | 只读和 CRUD 权限正确，writer 只发已确认字段，reader 保留未知字段；拒绝非法 URL/已确认非法 action、重复参数、类型不匹配、token 回显，也拒绝把旧文档猜测固化为 wire 合同 |
| 资源管理往返编排 | 公开 UI widget/integration 代表 case | 建立含多个未保存字段的角色 Draft -> 进入一种资源管理页 -> 创建并选择资源 -> 返回编辑页 | 无关字段和脏状态保留，资源目录刷新，新资源按产品规则选中，角色保存 API 调用数仍为 0；知识库/MCP/插件共用同一导航与 Draft 机制时以一类代表，三类仍保留各自 repository/schema case |
| 可控产品主干 | Integration test with fake repositories/player | 登录 -> 设备 -> AI 角色 -> 新建 -> 保存 -> 绑定 -> 返回，再打开确认使用中 | 从公开 UI 完成且状态可恢复；拒绝仅直接调用 controller、错误设备上下文或绑定前保存遗漏 |
| 现有产品回归 | 全量 `flutter test`、`integration_test/core_flow_test.dart` | 执行已有 auth/device/live/contact 流 | 原能力全部通过，设备入口布局更新后的断言明确；不能用新 AI case 隐藏现有失败 |
| 静态与双端闭包 | Flutter；format/analyze/release_check/build | 按 README/发布检查表运行 | 命令返回 0，lock 稳定，Android/iOS Debug/Release no-codesign 构建通过；build 不等于线上互操作 |

### 真实环境验证

| 能力 | 环境 | 操作与通过信号 |
|---|---|---|
| 生产 JSON API 互操作 | 专用 `xiaotai.chat` 测试账号、已绑定设备 | 读取默认/列表；创建唯一前缀角色；更新所有字段；绑定/恢复默认；删除并确认列表/绑定事实；记录时间、候选 commit、request-id 和脱敏结果 |
| 知识库真实链路 | 同账号、小型非敏感 `.txt` fixture | 创建索引、上传、观察文档、关联/移除、删除文件/索引；服务端状态可达且最终清理成功 |
| MCP/插件真实链路 | 同账号、无真实秘密的测试 MCP URL/fixture | 创建、编辑、选择进角色、删除；若没有合规测试 MCP endpoint，只证明 CRUD/schema，把真实工具调用明确保留为设备/服务端范围外 |
| Android/iOS 音色 | 两端真机、HTTPS sample URL | 播放、切换、暂停/后台/返回均停止；无残留音频；随后实时页 remote audio playing 且按住说话可用 |
| 可访问性与设备形态 | Android/iOS 真机/模拟器及平板宽度 | 大字体、键盘、横竖屏、读屏标签可操作；无裁切和不可达提交/删除动作 |

## 多人对讲

### 自动化回归

| 能力/风险 | 测试层与入口 | Setup / Action | 结果判定与必须拒绝的错误 |
|---|---|---|---|
| 房间模型与前向兼容 | Group Talk；model unit tests | 解析完整、缺少可选字段、未知字段和未知 `state` 快照；序列化 leave identity | 已知字段与 fallback 正确，未知字段不致崩溃，assignment 原样回传；拒绝非对象、已加入却无可用退房身份 |
| 输入接纳/拒绝 | Controller unit tests | create 空/4 位/非法密码；join 6 位房号与空/4 位密码，覆盖全角数字、空格、长度边界 | 只接受 Web 合同，合法空密码不误拒；拒绝非法输入且不调用 Repository |
| HTTP 合同 | Repository + stub Dio tests | GET、create、join、leave；路径含需编码 deviceId；业务 code、超时、401、非法响应 | `ServiceKind.call`、方法/path/body 正确，request-id/业务失败保留；拒绝非 200 假成功、密码进入 query 或日志 |
| 命令与单次校验 | Controller unit tests | 成功命令后 GET 成功/失败；写失败；快速重复点击 | 每次成功写恰有一次 GET；校验失败保留命令快照，写失败保留原状态；拒绝第二次 POST 和“命令成功=已加入” |
| 无轮询合同 | Controller/widget tests with fake clock/call counter | 首次加载和写后校验完成后推进时间并保持页面前台；再触发显式设备列表刷新 | 无新增 GET/POST，只有用户显式刷新产生新 GET；拒绝 timer、后台轮询或隐藏重试 |
| assignment 竞态 | Controller unit tests | 打开退房确认后收到新 assignment，再确认旧操作 | 旧确认不提交或按冻结 identity 明确拒绝，不能退出新房间；Repository 收到完整配对字段 |
| 首次加载/迟到响应 | Controller unit tests | 首次失败重试、已有快照刷新失败、快速重载、dispose 后完成 | 初始错误可重试，旧快照保留并告警，最新意图获胜，销毁后无更新 |
| 设备卡摘要 | Device controller/widget tests | 多设备摘要混合成功/失败、超过 4 台、刷新时旧请求迟到、desired joined 但 offline | 主列表先可见、并发不超过 4、单卡隔离、关系点按 desired state、online 覆盖分离；拒绝整页失败或旧摘要串卡 |
| 房间页公开 UI | Widget tests，390×844、宽屏 >=720、200% text scale | 创建无密码/有密码、加入、过渡状态、解散、退出确认、同步失败 | 当前主题下无溢出，按钮/表单/提示可达，密码遮挡，状态文案一致；拒绝手机发言入口、成员列表或轮询状态 |
| 导航与相邻能力 | App widget tests | 从设备卡进入/返回，验证设备卡各入口 | stable route 可恢复，返回摘要更新，实时/联系人/AI仍可达；拒绝覆盖其他功能入口 |
| 可控产品主干 | `integration_test/core_flow_test.dart` + fake repositories | 登录 -> 设备 -> 多人对讲 -> 创建/状态 -> 退出 -> 返回设备卡 | 从公开 UI 完成，状态和调用顺序正确；拒绝直接驱动 Controller 或把 fake 写成真实服务成功 |
| 现有产品回归 | 全量 `flutter test` | 运行 auth/device/live/contact 及已落地其它 feature tests | 原有测试全绿，设备卡更新断言明确；不能删除已有断言来掩盖布局/导航回归 |
| 静态与双端闭包 | Flutter；format/analyze/release_check/build | 按发布入口执行 | 命令退出 0，Android/iOS Debug/Release no-codesign 构建通过；build 不等于房间或音频资格 |

### 真实环境验证

| 能力 | 环境 | 操作与通过信号 |
|---|---|---|
| 真实 API 主干 | 授权测试账号、两台已绑定设备 | A 创建无密码房，B 加入，GET 最终均为 joined、同一房间号、online_count=2；B 退出后状态和人数更新；再覆盖 4 位密码正确/错误 |
| 跨账号合同 | 两个授权测试账号、各自设备 | A 建房、B 用房间号/密码加入；服务端允许则记录通过，拒绝则记录真实业务规则；客户端不额外拦截 |
| 离线与忙碌恢复 | 可控上下线设备及能触发设备忙的现有通话能力 | 离线时为 waiting_device，上线后自动 joined；忙时 suspended，结束后自动回房；客户端只刷新展示，不参与重试 |
| 双设备实际音频 | 两台实体设备和安静环境 | 两端默认能听；分别按住各自实体说话键，对端实际听到；手机无麦克风占用、无 App 音频参与 |
| 房间生命周期 | 可清理测试房间；24 小时解散可由服务端记录或受控等待验证 | 全部设备退出后的服务端状态符合合同；没有经济可行的 24 小时观察时保留为服务端资格缺口，不伪造客户端通过 |
| Android/iOS UI 与恢复 | 两端真机，含大字体/横竖屏 | 创建/加入/退房、前后台和网络失败可恢复，无裁切、重复写或密码泄漏；平台行为一致 |
