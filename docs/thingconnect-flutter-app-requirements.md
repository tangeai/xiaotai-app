# ThingConnect Flutter App 需求文档

> 文档版本：V1.0
>
> 梳理日期：2026-08-20
>
> 目标：以 ThingConnect Web 体验平台为基准，建设功能等价的 Flutter 移动端 App，供产品、UI、Flutter、服务端和测试共同评审与开发。
>
> 版本说明：本文中的 SDK 版本数字是 2026-08-20 的设计基线；当前候选身份统一以[发布检查表](./release-checklist.md)为准。

## 1. 调研依据与结论

### 1.1 调研依据

- 线上页面：<https://xiaotai.chat/devices>
- Web/服务端源码：`<local-project-path>`
- 源码基线：分支 `main`，提交 `87d4bd7d945dc302f0934c020a428eb1ff7f95bc`
- 重点源码：
  - `thing-connect/user-server/static/auth.html`
  - `thing-connect/user-server/static/devices.html`
  - `thing-connect/user-server/static/bind.html`
  - `thing-connect/user-server/static/player.html`
  - `thing-connect/user-server/static/contacts.html`
  - `thing-connect/ai-server/static/agent.html`
  - `thing-connect/api-reference.md`
  - `thing-connect/user-server/handler/*`
  - `thing-connect/ai-server/handler/*`
  - `thing-connect/call-server/handler/*`
- TiRTC 官方文档调研基线：`sha256:862b33204f0e37ee56f95fd416cc4d788b2e4e968751fee223d13ac562c72e91`
- TiRTC Flutter SDK 调研基线：`tirtc_flutter: 2.3.1`

### 1.2 核心结论

Flutter App 的等价功能范围不只是设备列表，而是以下八个模块：

1. 邮箱登录、注册、忘记密码与人机验证。
2. 设备列表、在线状态、配额、命名和解绑重置。
3. 6 位验证码绑定和 12 位设备 ID 绑定。
4. 设备实时视频、远端音频、静音和按住说话。
5. 设备多人对讲房间的创建、加入、状态查看和退出。
6. AI 智能体创建、编辑、删除、绑定与默认角色查看。
7. 智能体关联的音色、知识库、MCP 工具和设备插件管理。
8. 设备联系人、VoIP 联系人、联系人申请、审批、备注和删除。

Flutter App **不直接连接 MQTT Broker**。设备绑定、解绑通知和联系人变更通知由服务端与设备之间通过 MQTT 完成；App 调用 HTTP API 即可。实时预览和按住说话也不走 MQTT，而是通过 TiRTC Flutter SDK 直连设备。

### 1.3 Web 历史兼容点

Flutter 实现应以当前后端 handler 和 `api-reference.md` 为准，不要机械复制静态 HTML 中的旧兼容逻辑：

- 登录页静态脚本仍优先判断业务码 `401`，当前登录凭证错误契约为 `4091`。
- 绑定页静态脚本仍保留 `4001/4004/6003` 等旧映射，当前接口主要使用 `4002/4040/6004`。
- 设备页把“接口失败”和“设备为空”渲染成同一个空状态，Flutter 必须区分。
- Web 实时页取得 `endpoint` 和 `in_call` 后未实际使用；Flutter 保留字段兼容接口响应：`in_call` 用于非阻塞提示，当前生产播放不把业务接口返回的 `endpoint` 传给 TiRTC SDK，使用 SDK 默认传输入口。
- 智能体“上传图片”按钮没有绑定事件和后端接口，不属于已实现能力。

## 2. 产品目标与范围

### 2.1 产品目标

- 在 Android/iOS App 中复现 Web 端完整用户闭环。
- 用户可完成“注册或登录 -> 绑定设备 -> 查看实时音视频 -> 按住说话”。
- 用户可为已绑定设备创建或加入多人对讲房间；手机只管理设备入房安排，不作为房间音频成员。
- 用户可继续配置设备智能体和管理设备联系人。
- App 不保存应用级密钥、设备密钥，不自行生成 TiRTC Token。
- 页面状态、错误提示和资源释放达到可用于真实联调的质量，不照搬 Web 中把接口失败显示为空数据等弱处理。

### 2.2 目标平台

首期建议：

- Android API 24 及以上。
- iOS 13.0 及以上。
- 手机竖屏为主，兼容平板和横屏实时视频页。

官方 Flutter SDK 同时支持 macOS、OpenHarmony/HarmonyOS NEXT，但不作为本需求首期验收平台；如需纳入，应补充平台权限、文件选择、人机验证和发布流程验收。

### 2.3 功能优先级

| 里程碑 | 功能 | 说明 |
|---|---|---|
| M1 核心闭环 | 登录/注册/找回密码、设备列表、绑定、命名、解绑、实时音视频、按住说话 | 达成 Web 主流程等价 |
| M2 完整等价 | 多人对讲、智能体、音色、知识库、MCP、设备插件、联系人 | 达成 `/devices` 全部入口等价 |
| M3 体验增强 | 连接重试、`in_call` 提示、日志导出、弱网状态、可访问性 | Web 当前未完整实现，但建议产品化补齐 |

### 2.4 明确不在范围内

- 设备端注册、设备端 MQTT 连接和设备固件实现。
- App 直接调用 `POST /v1/device/report`、`GET /v1/device/tts`、`POST /v1/device/token`。
- 微信小程序 IoT VoIP 呼叫页面。
- App 发起设备间音视频呼叫。当前 Web 只提供联系人管理，呼叫由设备端发起。
- AI 语音会话本身。App 只管理智能体配置；AI 对话连接由设备端使用 `/v1/ai/token`。
- 智能体头像上传。Web 中“上传图片”按钮当前没有文件处理或上传接口，只是占位 UI。

## 3. 用户、前置条件与术语

### 3.1 用户角色

| 角色 | 权限 |
|---|---|
| 未登录用户 | 登录、注册、发送验证码、重置密码 |
| 已登录用户 | 管理本人账号下设备、智能体和联系人 |
| 设备端 | 上报验证码、接收绑定/解绑信令、提供实时媒体、消费对讲音频 |
| 业务服务 | 校验用户与设备归属、签发短期 Token、代理 AI 云服务、发送 MQTT 信令 |

### 3.2 关键术语

| 术语 | 含义 |
|---|---|
| `user_jwt` | 登录或注册返回的用户 JWT，App 调用用户侧接口的 Bearer Token |
| `device_id` | 设备 ID，示例格式 `TIRZ00000001` |
| `rtc_token` | `/v1/user/device/rtc-token` 返回的短期 TiRTC 连接 Token，有效期 1 小时 |
| `stream 10` | 设备到 App 的 G.711A 音频流 |
| `stream 11` | 设备到 App 的 H.264 视频流 |
| `stream 14` | App 到设备的按住说话音频流 |
| `source:auto` | 同账号设备自动建立的联系人，不允许删除 |
| `source:manual` | 跨账号申请并审批后建立的设备联系人，可删除 |
| `type:voip` | 微信小程序授权产生的 VoIP 联系人，只能改备注，不能在本 App 删除授权 |

## 4. 总体业务流程

### 4.1 App 导航流程

```mermaid
flowchart TD
    A["启动 App"] --> B{"本地存在 user_jwt?"}
    B -- 否 --> C["登录 / 注册 / 找回密码"]
    B -- 是 --> D["拉取设备列表"]
    D --> E{"JWT 有效?"}
    E -- 否 --> C
    E -- 是 --> F["我的设备"]
    F --> G["绑定设备"]
    F --> H["实时监控与按住说话"]
    F --> I["智能体配置"]
    F --> J["联系人管理"]
    F --> K["修改名称 / 重置设备"]
```

### 4.2 设备绑定流程

```mermaid
sequenceDiagram
    participant D as 设备端
    participant MQTT as MQTT Broker
    participant API as user-server
    participant APP as Flutter App

    D->>API: POST /v1/device/report
    API-->>D: 6 位验证码 + 临时 MQTT 凭证
    D->>MQTT: 临时连接并播报验证码
    APP->>API: POST /v1/user/device/bind {code}
    API->>MQTT: auth_grant(device_id, device_key)
    MQTT-->>D: 绑定授权
    API-->>APP: device_id + bind success
    APP->>API: GET /v1/user/device/list
    API-->>APP: 已绑定设备列表
```

设备 ID 绑定使用 `POST /v1/user/device/bind-by-id`，要求设备 ID 已在设备池中；未归属设备还必须近期在线证明持有对应设备密钥。

### 4.3 实时预览与对讲流程

```mermaid
sequenceDiagram
    participant APP as Flutter App
    participant API as user-server
    participant RTC as TiRTC
    participant D as 设备端

    APP->>API: GET /v1/user/device/rtc-token?device_id=...
    API-->>APP: token + app_id + endpoint + in_call
    APP->>RTC: TiRtc.initialize(app_id)
    APP->>RTC: TiRtcConn.connect(device_id, token)
    RTC-->>D: 新连接
    D-->>APP: stream 10 音频 + stream 11 视频
    APP->>RTC: subscribeAudio(10) + subscribeVideo(11)
    APP->>D: 按住期间发送 stream 14 G.711A 音频
    APP->>RTC: 离页时取消订阅、detach、disconnect、dispose
```

## 5. 信息架构与路由

```text
App
├── 启动页 / Session Router
├── 账号
│   ├── 登录
│   ├── 注册
│   └── 找回密码
├── 我的设备
│   ├── 绑定设备
│   │   ├── 验证码绑定
│   │   └── 设备 ID 绑定
│   ├── 修改设备名称
│   ├── 重置设备
│   ├── 实时监控
│   ├── 多人对讲
│   ├── 智能体配置
│   │   ├── 智能体列表/编辑
│   │   ├── 知识库管理
│   │   ├── MCP 工具管理
│   │   └── 设备插件管理
│   └── 联系人管理
│       ├── 联系人申请
│       ├── 待审批
│       └── 联系人列表/备注/删除
└── 退出登录
```

建议 Flutter 路由：

| 路由 | 参数 | 页面 |
|---|---|---|
| `/auth/login` | 无 | 登录 |
| `/auth/register` | 无 | 注册 |
| `/auth/reset-password` | 无 | 找回密码 |
| `/devices` | 无 | 我的设备 |
| `/devices/bind` | 可选 `mode=code/id` | 绑定设备 |
| `/devices/:deviceId/live` | `DeviceSummary` 可作为 extra | 实时监控 |
| `/devices/:deviceId/group-talk` | 设备 ID，`DeviceSummary` 可作为 extra | 多人对讲 |
| `/devices/:deviceId/agent` | 设备 ID | 智能体配置 |
| `/devices/:deviceId/agent/new` | 设备 ID | 新建智能体 |
| `/devices/:deviceId/agent/:agentId` | 设备 ID、角色 ID | 查看或编辑智能体 |
| `/devices/:deviceId/agent/resources/knowledge` | 设备 ID | 知识库与文件 |
| `/devices/:deviceId/agent/resources/mcp` | 设备 ID | MCP 工具 |
| `/devices/:deviceId/agent/resources/plugins` | 设备 ID | 设备插件（只读管理） |
| `/devices/:deviceId/contacts` | 设备 ID | 联系人管理 |

### 5.1 页面与接口映射

| 页面 | 进入时调用 | 用户操作调用 |
|---|---|---|
| 登录 | `GET /v1/config/captcha` | `POST /v1/user/login` |
| 注册 | `GET /v1/config/captcha` | `POST /v1/user/send-code`、`POST /v1/user/register` |
| 找回密码 | `GET /v1/config/captcha` | `POST /v1/user/password-reset/send-code`、`POST /v1/user/password-reset` |
| 我的设备 | `GET /v1/user/device/list` | `GET /v1/user/quota`、`PUT /v1/user/device/name`、`DELETE /v1/user/device/reset` |
| 绑定设备 | 无 | `POST /v1/user/device/bind` 或 `POST /v1/user/device/bind-by-id` |
| 实时监控 | `GET /v1/user/device/rtc-token` | TiRTC Flutter SDK，不调用 MQTT |
| 多人对讲 | `GET /v1/user/device/list`、`GET /v1/call/group/web/device/:deviceId` | `POST .../create`、`POST .../join`、`POST .../leave`；写后仅执行一次 GET 校验 |
| 智能体 | 角色绑定、角色列表、默认角色、音色、知识库、MCP、插件接口 | 各资源 CRUD、设备角色绑定 |
| 联系人 | 设备列表、联系人列表、待审批列表 | 申请、审批、备注、删除接口 |

## 6. 全局页面设计规范

### 6.1 视觉方向

Flutter App 延续 Web 端轻量设备控制台风格，但不机械复制桌面布局。设计目标是专业、简洁、克制：信息层级清楚、细边框和留白优先、阴影只用于浮层和重点卡片，不增加与业务无关的渐变大背景、装饰插画或复杂动效。

视觉基准来自线上 `/devices` 和同仓库 `user-server/static/auth.html`：

- 设备页使用白色顶栏、浅灰页面背景、emerald 主操作、16 px 圆角卡片和居中空态。
- 登录页使用深灰正文、teal 强调色、白色表单卡片、细边框和柔和阴影。
- Flutter 保持 ThingConnect 品牌一致，不沿用 Web 登录页的“TiRTC · OPEN EXAMPLES”站点导航文案。

| Token | 值 | 用途 |
|---|---|---|
| `ink` | `#172026` | 主标题、关键正文、主要提交按钮 |
| `muted` | `#687279` | 辅助说明 |
| `subtle` | `#8A9491` | 次级信息、占位文案 |
| `line` | `#DFE4E2` | 卡片、输入框、分隔线 |
| `background` | `#F9FAFB` | 页面背景 |
| `surface` | `#FFFFFF` | 顶栏、卡片、弹窗 |
| `accent` | `#0F766E` | 链接、焦点、品牌强调 |
| `success` | `#10B981` | 在线状态、成功、添加设备 |
| `danger` | `#EF4444` | 错误和危险操作 |
| `warning` | `#F59E0B` | 警告提示 |

视频页使用独立黑色沉浸背景，控件使用半透明深色容器，不把整个 App 改为深色主题。

### 6.2 排版与布局

- 不额外引入网络字体；使用系统中文字体栈，保证 Android/iOS 字重和加载稳定。
- 页面标题建议 22-24 sp、700；卡片标题 16-17 sp、700；正文 14-15 sp；辅助文字 12-13 sp。
- 手机页面水平安全间距 20 px，紧凑设备不低于 16 px；内容区垂直间距使用 8/12/16/24/32 px 递进。
- 登录/注册/找回密码内容最大宽度 430 px；手机单列，平板仍保持居中窄卡片。
- 表单卡片圆角 20 px，普通业务卡片圆角 16 px，输入框与按钮圆角 10 px；不混用大量不同圆角。
- 输入框和主要按钮高度不低于 48 px；所有可点击区域不小于 44 x 44 px。
- 顶栏高度约 60-64 px；手机端不复制 Web 的大面积左右留白。
- 设备 ID、MAC 使用系统等宽字体；普通文本使用平台默认产品字体。

### 6.3 组件风格

- **品牌标识**：30-32 px 圆角方形标识加 `ThingConnect` 字标；页面内不使用超大 Logo 占据主要空间。
- **顶栏**：白色背景、底部 1 px 分隔线、无常驻阴影；标题左对齐，次级操作使用图标或轻量描边按钮。
- **卡片**：白色背景、1 px `line` 边框；普通卡片无阴影，登录卡片和弹窗使用低透明度柔和阴影。
- **输入框**：白色填充、10 px 圆角；聚焦时显示 `accent` 边框和轻量焦点环。
- **主要按钮**：认证提交使用深色或 `accent` 实底；设备添加使用 `success` 实底；禁用态保持可辨识但不抢视觉。
- **次级按钮**：白色或浅灰底、细边框；危险操作使用红色文字和浅红背景，不使用大面积纯红。
- **空态**：64 px 浅绿色细边框图标容器、明确标题和一行引导，不使用娱乐化插画。
- **加载/错误**：布局位置与空态一致，避免页面状态切换时大幅跳动。
- **动效**：只保留 150-200 ms 的页面淡入、按钮反馈和状态切换，不引入循环装饰动画。

### 6.4 通用交互

- 页面首次请求显示骨架屏或居中加载，不显示空状态。
- 空数据、接口失败、无权限必须是三种不同状态。
- 所有提交按钮在请求期间禁用并显示进行中状态，避免重复提交。
- 所有删除、解绑操作必须二次确认。
- 成功使用 Snackbar/Toast；不可恢复错误使用页面错误态或对话框。
- `401` 统一清除安全存储中的 Token，并跳转登录页。
- 返回页面时，设备列表和联系人列表应重新拉取或按失效策略刷新。

### 6.5 低保真页面关系

```text
┌──────────────────────────────┐
│ ThingConnect           退出  │
├──────────────────────────────┤
│ 我的设备 (2)          [刷新] │
│ ┌──────────────────────────┐ │
│ │ 客厅设备       TIRZ...   │ │
│ │ ● 在线  摄像头  带屏     │ │
│ │ MAC / 绑定时间       重置 │ │
│ │ [实时] [智能体] [联系人] │ │
│ └──────────────────────────┘ │
│                       [+ 添加]│
└──────────────────────────────┘
```

## 7. 页面详细需求

### P01 启动页与会话路由

**目标**：决定进入登录页还是设备列表。

**逻辑**：

1. 从安全存储读取 `user_jwt`。
2. 无 Token 直接进入登录页。
3. 有 Token 则进入设备列表并调用设备列表接口验证。
4. 返回 `401` 时清理 Token 和用户缓存，跳转登录页。
5. 不要求本地解析 JWT 作为唯一有效性判断，服务端响应是最终依据。

**状态**：启动中、路由成功、网络不可用。网络不可用且有本地 Token 时可进入设备页错误态，不应误判为退出登录。

**视觉**：浅灰背景，居中显示紧凑品牌标识和小尺寸进度指示；不显示独立大卡片或开发状态文案。

### P02 登录页

**布局**：顶部紧凑品牌栏；中间白色卡片；卡片内依次为页面标题与说明、邮箱、密码、登录按钮，以及注册和忘记密码入口。

**视觉验收**：

- 手机卡片距屏幕左右至少 20 px，最大宽度 430 px，圆角 20 px。
- 标题左对齐，不使用居中的超大品牌图标；输入框和提交按钮高度至少 48 px。
- 登录、注册和找回密码复用同一页面骨架，避免路由切换时整体布局跳动。
- 登录页必须展示可用表单、提交状态和接口错误，不再显示工程阶段占位提示。

**字段**：

| 字段 | 校验 |
|---|---|
| 邮箱 | 必填、邮箱格式 |
| 密码 | 必填 |

**流程**：

1. 页面初始化请求 `/v1/config/captcha`。
2. `captcha_id` 非空时，登录提交前完成易盾验证，取得 `validate`。
3. 调用登录接口。
4. 成功后将 `token` 写入系统安全存储，清空旧账号缓存，进入设备列表。

**错误提示**：邮箱或密码错误、人机验证失败、配置加载失败、网络失败、服务异常。

### P03 注册页

**布局**：复用登录页品牌栏、标题区和卡片；邮箱、邮箱验证码、获取验证码按钮、密码、确认密码、创建账号按钮。验证码输入与按钮同一行，窄屏保证输入区域可收缩且按钮不换行。

**校验**：

- 邮箱格式正确。
- 邮箱验证码为 6 位数字。
- 密码不少于 6 位。
- 两次密码一致。

**交互**：

- 获取验证码前按配置执行易盾验证。
- 发码成功进入 60 秒倒计时，期间按钮禁用。
- 注册成功直接保存返回的 `token` 并进入设备列表。

### P04 找回密码页

**布局**：复用认证页面骨架；注册邮箱、6 位验证码、获取验证码、新密码、确认新密码、重置按钮、右对齐返回登录入口。

**隐私提示**：发码成功统一显示“如该邮箱已注册，验证码将发送至该邮箱”，不得暴露邮箱是否注册。

**限制**：同一邮箱发码每分钟 1 次；同一 IP 每分钟 10 次。验证码尝试次数受服务端限制。

### P05 我的设备页

**布局**：

- AppBar：白色顶栏、ThingConnect 品牌、账号入口或退出按钮，底部 1 px 分隔线。
- 标题：“我的设备（N）”。
- 刷新使用轻量描边按钮或图标按钮，不与主操作竞争。
- 设备卡片列表。
- 右下角绿色“添加设备”扩展浮动按钮，包含加号和文字。

**设备卡片内容**：

- 设备名称，空时显示“未命名设备”。
- 修改名称入口。
- `device_id`。
- 在线/离线状态点。
- 能力标签：摄像头、带屏。
- MAC、绑定时间。
- 重置入口。
- 多人对讲摘要：加载中、未加入、房间已解散、失败或“房间号 · 状态/在线人数”；摘要失败不影响设备主信息。
- 四个操作：实时、AI 角色、联系人、多人对讲；窄屏允许 2×2，宽卡片可单行，点击区域不小于 44×44。
- `desired_state == joined` 时多人对讲入口显示关系点；该点表示已有入房安排，不代表设备在线或已经进入房间。

**状态**：

| 状态 | 表现 |
|---|---|
| 加载中 | 设备卡片骨架屏 |
| 有数据 | 卡片列表，下拉刷新 |
| 空数据 | 设备图标、“还没有设备”、绑定引导 |
| 加载失败 | 错误文案、重试按钮；不得显示成“还没有设备” |
| Token 失效 | 清 Token 后进入登录页 |

**视觉验收**：

- 页面背景、顶栏、标题层级、空态和添加设备按钮与 Web `/devices` 保持同一视觉语言。
- 空态图标位于 64 px 浅绿色细边框圆角容器中，标题为“还没有设备”，说明为“点击添加设备，输入验证码完成绑定”。
- 设备卡片圆角 16 px、细边框、低或无阴影；在线卡片可使用浅绿色边框，不通过强阴影区分。
- 手机单列，宽度大于约 720 px 后才允许双列。

**添加设备**：点击前请求剩余配额；`quota <= 0` 时提示联系管理员扩容，否则进入绑定页。

**设备离线**：为保持 Web 行为，实时入口仍可点击，由连接页给出明确失败和重试；也可在产品评审时决定改为禁用。

### P06 修改设备名称弹窗

**字段**：设备名称，必填，最多 13 个 Unicode 字符；显示实时字数 `x / 13` 和设备 ID。

**说明**：名称用于设备列表和微信设备来电显示。微信已保存旧授权名称时，需要清除旧授权并重新授权才会看到新名称。

**成功**：关闭弹窗、提示“设备名称已保存”、刷新设备列表。

### P07 重置设备确认弹窗

**文案**：重置后设备将解绑，需重新绑定才能恢复使用；操作不可撤回。

**结果**：

- 成功后移除设备卡片并刷新配额。
- 服务端会清理设备名称、AI 角色绑定、联系人/房间、VoIP 授权和 profile，并在设备在线时推送解绑通知。

### P08 绑定设备页

顶部返回按钮，页面内使用分段控件切换两种方式。

#### P08-A 验证码绑定

**说明区**：

1. 给设备上电并接入 Wi-Fi。
2. 等待设备语音播报 6 位数字验证码。
3. 输入听到的验证码。

提示验证码有效期 190 秒，并确认当前只有一台设备处于激活播报状态。

**输入**：仅数字、固定 6 位；不足 6 位时按钮禁用。

**结果页**：成功显示设备 ID并返回设备列表；失败根据错误码显示“重新输入验证码”或返回列表。

#### P08-B 设备 ID 绑定

**说明区**：设备已内置设备 ID 和设备 Key，已正常上电联网；设备 ID 必须在账号配额内。

**输入**：设备 ID，Web 占位示例为 `TIRXXXXXXXXX`，产品约定 12 位；客户端做非空和基础格式校验，最终以服务端校验为准。

**结果页**：成功返回设备列表；失败允许重新输入。

### P09 实时监控页

**页面设计**：

```text
┌──────────────────────────────┐
│ < 设备名称/ID       ● 已连接 │
├──────────────────────────────┤
│                              │
│       16:9 远端视频画面       │
│                              │
├──────────────────────────────┤
│ 连接质量     [按住说话] [声音]│
└──────────────────────────────┘
```

**状态机**：`idle -> fetchingToken -> initializing -> connecting -> connected -> reconnecting/failed -> disposed`。

**功能**：

- 展示设备 ID，若已有设备名称则优先展示名称并以 ID 为副标题。
- 获取 RTC Token 后初始化 SDK并连接设备。
- 显示 `stream 11` 视频，播放 `stream 10` 音频。
- 声音按钮支持静音/恢复；Web 当前实际默认有声。
- 长按“按住说话”时申请/确认麦克风权限并发送 `stream 14`；松开、手指移出、系统中断、页面失焦时必须停止。
- 首次拒绝权限显示解释和重试；永久拒绝时引导去系统设置。
- 连接失败显示错误摘要、错误码和重试，不自动无限重连。
- `in_call=true` 时当前服务仍签发 Token。等价实现可继续连接；产品化建议先提示“设备正在其他通话中，预览可能失败或被中断”。

**生命周期**：

- App 进入后台时至少停止对讲；是否保持预览连接由产品和耗电策略决定，首期建议断开。
- 页面销毁、切换设备、退出登录时必须完整释放输入、订阅、输出和连接对象。
- 连接成功不等于首帧；只有视频状态进入 `rendering` 才显示“画面已连接”。

### P09-B 多人对讲页

该页管理所选设备的房间 assignment，不让手机加入语音房，也不申请手机麦克风权限。

- 首次进入先确认设备仍属于当前账号，再读取 `GET /v1/call/group/web/device/:deviceId`；首次失败显示可重试错误，已有快照的刷新失败保留旧结果并显示同步警告。
- 未入房时可创建无密码或 4 位 ASCII 数字密码房间，也可用 6 位 ASCII 数字房间号与可选 4 位密码加入。
- 当前房间展示可选择的房间号、密码状态、设备在线状态、在线设备数以及 `assigned`、`waiting_device`、`suspended`、`connecting`、`joined`、`connect_failed`、`left`、`room_closed` 八种状态；未知状态显示“正在同步”。
- 创建、加入、退出均为不可自动重试的写操作；提交期间禁用重复操作。写成功只表示服务端接受安排，随后立即且仅执行一次 GET；校验失败保留命令快照并提示返回设备列表刷新。
- 退出前冻结当前 `room_id + assignment_version` 并二次确认；确认期间 assignment 已变化时不得退出新房间。
- 页面无轮询、后台定时器、成员名单、手机收听或手机发言入口。设备上线、忙碌恢复、失败重试与 24 小时空房解散由服务端/设备负责。
- 返回设备列表后刷新对应设备摘要；真实密码、JWT 和请求/响应 body 不进入日志、错误提示、持久化或测试快照。

### P10 智能体配置页

移动端使用“列表页 -> 编辑页”两级结构，不照搬桌面双栏。

#### P10-A 智能体列表

- 顶部显示当前设备 ID 和当前绑定角色。
- 搜索框按名称过滤。
- 列表包含系统默认角色和当前用户创建的角色。
- 默认角色只读，显示“系统默认”标签。
- 当前绑定角色显示“已绑定”状态。
- 底部“新建智能体”。

#### P10-B 智能体编辑

| 分区 | 字段/功能 | 规则 |
|---|---|---|
| 基础 | 名称 | 必填 |
| 基础 | 描述 | 可选，写入 `user_params.description` |
| 行为 | 角色设定 Prompt | 必填 |
| 行为 | 开场白 | 可选 |
| 语音 | 音色 | 支持全部/中文/英文/日文/韩文过滤及试听 |
| 语音 | 语速、音调 | `0.5-2.0`，步长 `0.1` |
| 模型 | LLM 模型 | 当前 Web 固定 `qwen3.5-flash`、`qwen3.7-plus` |
| 知识 | 知识库 | 无或选择一个索引 |
| 记忆 | 长期记忆 | 开关 |
| 工具 | MCP 工具 | 多选，可进入管理页 |
| 工具 | 设备插件 | 多选，可进入管理页 |

**操作**：保存、删除、绑定到当前设备。新建角色必须先保存获得 ID，再允许绑定。

**默认角色**：不可修改、不可删除；用户需要新建自定义角色后绑定。

**删除角色**：二次确认。若该角色已绑定当前设备，删除后清除绑定，设备回退默认角色。

**头像**：等价首期显示默认头像；不实现 Web 的无效“上传图片”占位按钮，除非服务端新增明确接口。

### P11 知识库管理

**列表/选择**：列出当前用户知识库和服务端配置的默认知识库；`is_default=true` 的默认资源全只读，索引编辑/删除、上传并关联、重新关联和解除关联入口均禁用。文件 DELETE 只允许本人上传文件清单明确返回的文档 ID，不以“出现在某个索引内”推断所有权。

**创建/编辑字段**：名称、描述、关联文档 ID。

**文件功能**：上传、查看索引内文档、列出本人上传文件、从索引移除、重新关联上传成功但未关联的文件、删除本人文件。建议允许 `.txt/.pdf/.doc/.docx/.md/.json`。

**上传状态**：选择文件、上传中、上传成功、索引关联中、处理状态 `ready` 或服务端返回值、失败重试。上传与关联共用可取消 operation；页面退出或用户取消后不得继续详情 GET/关联 PUT。上传已成功但关联失败的文件必须可在重开页面后从本人文件列表恢复。

**限制**：服务端未声明统一文件大小上限，App 不应自行承诺；遇到参数或网关大小错误时展示服务端信息。创建数量受服务端配额约束。

### P12 MCP 工具管理

**字段**：

- 工具名称，必填。
- 描述，可选。
- MCP URL，必填，HTTPS 优先。
- 传输类型：`sse` 或 `streamableHttp`。
- 是否启用。
- 鉴权类型：无或 `BearerToken`。
- Bearer Token：选中鉴权时必填，密码输入样式，不回显、不记录日志。

**功能**：列表、新建、详情、编辑、删除、在智能体中勾选。`/mcp/tools` 全局项只读；`/mcp/app-tools` 还可能返回全局默认应用项，因此列表不直接开放删除，详情只有返回非空 `app_id`、能证明是本人应用项时才开放编辑和删除，否则按只读处理。已有 Bearer 工具可改为无鉴权并发送 `authentication:null`；若继续使用 Bearer，必须重新输入 token。

### P13 设备插件管理

**读取字段**：名称、描述、设备动作 `action`、输入参数、返回参数。

**参数读取**：名称、类型、说明、默认值、是否必填、可选枚举；客户端必须宽容保留未知类型和未知字段。

**当前边界**：公开页面和历史文档对写入参数、类型、`action` 与枚举合同存在冲突。取得专用测试账号的脱敏 POST/PUT 探针前，不把任一旧约束固化成 writer。

**当前功能**：列表、详情、在智能体中勾选。创建、编辑和删除 UI 在写合同确认前停线；读取能力和其它 AI 角色能力不受影响。

### P14 联系人管理页

**页面设计**：

```text
┌──────────────────────────────┐
│ < 设备             联系人管理│
├──────────────────────────────┤
│ 当前设备 [TIRZ00000001  v]   │
│ ┌ 添加联系人 ──────────────┐ │
│ │ [对方设备 ID] [发起申请] │ │
│ └──────────────────────────┘ │
│ 待审批 (1)                   │
│ [申请设备 -> 本机] [同意][拒绝]│
│ 我的联系人 (3)              │
│ ● TIRZ... 同账号  [改备注]   │
│ ● TIRZ... 手动 [改备注][删除]│
│ VoIP open_id 自动  [改备注]  │
└──────────────────────────────┘
```

**当前设备**：支持在本人已绑定设备间切换；从设备卡片进入时默认选中该设备。

**添加联系人**：输入对方设备 ID；不能添加自己。同账号设备自动接受，跨账号进入待审批。

**待审批**：展示用户名下所有设备收到的申请；可同意或拒绝。

**联系人类型**：

| 类型 | 展示 | 允许操作 |
|---|---|---|
| 同账号设备 `auto` | 在线状态、设备 ID、“同账号”标签 | 改备注；不可删除 |
| 跨账号设备 `manual` | 在线状态、设备 ID | 改备注、删除 |
| VoIP `voip` | VoIP 标签、OpenID、微信应用信息 | 改备注；授权移除不在本 App |

**备注**：最多 64 个 Unicode 字符；空字符串清空备注。

**刷新策略**：进入页面并行请求设备、联系人、待审批；切换设备只刷新联系人。当前 App 不直接订阅 MQTT，前台可手动刷新或短周期刷新待审批。

## 8. HTTP 接口总则

### 8.1 App 配置与 Base URL

| 配置项 | 值 |
|---|---|
| `apiBaseUrl` | `https://xiaotai.chat` |
| `httpLogEnabled` | 是否记录脱敏 HTTP 日志 |
| 用户接口 | `${apiBaseUrl}/v1/user/*` |
| 配置接口 | `${apiBaseUrl}/v1/config/*` |
| AI 接口 | `${apiBaseUrl}/v1/ai/*` |
| 联系人接口 | `${apiBaseUrl}/v1/call/*` |

nginx 已将 user-server、ai-server、call-server 统一到同一域名。当前 Web 端没有多套前端环境，Flutter 也只配置这一服务地址，避免在客户端暴露内部服务地址。

### 8.2 请求头与鉴权

未登录接口仅发送 `Content-Type: application/json`。登录后接口统一发送：

```http
Authorization: Bearer <user_jwt>
Content-Type: application/json
```

上传知识文件使用 `multipart/form-data`，不要手工覆盖 multipart boundary。

### 8.3 响应处理

常见响应包：

```json
{
  "code": 200,
  "msg": "ok",
  "data": {}
}
```

客户端必须同时判断 HTTP 状态和业务 `code`：

- user-server、ai-server 通常使用真实 HTTP 4xx/5xx，并在 body 中返回业务码。
- call-server 除 JWT 失败外，业务失败通常仍为 HTTP 200，必须检查 `code != 200`。
- 不建立脱离服务和接口语境的单一错误码表；同一 code 在不同服务可能含义不同。
- body 解析失败、超时、TLS 失败、无网络要转为客户端网络错误，不冒充业务错误。

### 8.4 Token 策略

- `user_jwt` 存系统安全存储，不使用普通 SharedPreferences 明文存储。
- 当前没有 refresh token 接口；任一鉴权接口返回 `401` 时退出到登录页。
- `rtc_token` 只保存在实时页面内存中，不持久化，有效期 1 小时。
- 切换账号时清空设备、角色、知识库和联系人缓存。

## 9. 账号接口

| 方法 | 路径 | 鉴权 | 请求 | 成功 data |
|---|---|---|---|---|
| GET | `/v1/config/captcha` | 否 | 无 | `{captcha_id}`；空串表示跳过人机验证 |
| POST | `/v1/user/send-code` | 否 | `{email,captcha_id?,validate?,user?}` | `null` |
| POST | `/v1/user/register` | 否 | `{email,password,code}` | `{token,user_id}` |
| POST | `/v1/user/login` | 否 | `{email,password,captcha_id?,validate?,user?}` | `{token,user_id}` |
| POST | `/v1/user/password-reset/send-code` | 否 | `{email,captcha_id?,validate?,user?}` | `null` |
| POST | `/v1/user/password-reset` | 否 | `{email,password,code}` | `null` |

关键错误：

| code | 含义 | App 处理 |
|---|---|---|
| `40000` | 参数或格式错误 | 定位到对应字段 |
| `40012` | 人机验证失败 | 重置验证后重试 |
| `40013` | 邮箱验证码无效或过期 | 保留邮箱，清空验证码 |
| `4090` | 邮箱已注册 | 引导登录 |
| `4091` | 邮箱或密码错误 | 登录页通用提示 |
| `429` | 发码或尝试过频 | 展示稍后重试，不自动重发 |

## 10. 设备管理接口

### 10.1 接口清单

| 方法 | 路径 | 请求 | 成功 data |
|---|---|---|---|
| GET | `/v1/user/quota` | 无 | `{quota}` |
| GET | `/v1/user/device/list` | 无 | `DeviceSummary[]` |
| PUT | `/v1/user/device/name` | `{device_id,device_name}` | `{device_id,device_name}` |
| POST | `/v1/user/device/bind` | `{code}` | `{device_id,msg}` |
| POST | `/v1/user/device/bind-by-id` | `{device_id}`；`mac` 通常不由公开 UI 提交 | `{device_id,msg}` |
| DELETE | `/v1/user/device/reset` | `{device_id}` | `{msg}` |
| GET | `/v1/user/device/rtc-token?device_id=...` | Query: `device_id` | `{token,app_id,endpoint,in_call}` |

### 10.2 设备列表模型

```json
{
  "device_id": "TIRZ00000001",
  "device_name": "客厅学习机",
  "status": 1,
  "mac": "AA:BB:CC:DD:EE:FF",
  "bind_time": "2026-06-18T12:00:00",
  "online": true,
  "up_video_mt": "h264",
  "down_video_mt": "mjpeg",
  "down_audio_mt": "amr",
  "audio_rate": 8000,
  "camera_rotation": 90,
  "aspect_ratio": 1.7777777778,
  "hor_mirror": true,
  "vert_mirror": false,
  "object_fit": "contain",
  "has_camera": true,
  "has_screen": true,
  "voip_room_type": "video"
}
```

Flutter 模型应保留服务端返回的全部媒体能力字段，即使实时预览首期只使用 `device_id/device_name/online/has_camera/has_screen`，避免后续 VoIP 或画面旋转扩展破坏模型兼容。

### 10.3 绑定错误处理

| code | 场景 | UI 文案/动作 |
|---|---|---|
| `4002` | 验证码错误或过期 | 重新触发设备并输入新验证码 |
| `4003` | 设备配额已用完 | 联系管理员扩容 |
| `4040` | 设备 ID 不在设备池 | 检查设备 ID |
| `5001` | MQTT 下发授权超时 | 提示网络波动，可重试；服务端可能已保留配额 |
| `6002` | 设备离线/无在线证明 | 重新上电联网后重试 |
| `6004` | 已被其他用户绑定 | 联系原账号或管理员重置 |
| `6011/6013` | MAC 不符 | 安全错误，不建议用户反复重试 |
| `6015` | 同 MAC 已绑定本账号其他设备 | 引导检查已有设备 |

### 10.4 多人对讲房间接口

全部接口使用现有 user JWT、`ServiceKind.call` 和统一业务 envelope；`deviceId` 必须作为单个 path segment 编码。

| 方法 | 路径 | 请求 | 成功 data |
|---|---|---|---|
| GET | `/v1/call/group/web/device/:deviceId` | 无 | 房间快照 |
| POST | `/v1/call/group/web/device/:deviceId/create` | `{password:""|"dddd"}` | 已接受的房间快照 |
| POST | `/v1/call/group/web/device/:deviceId/join` | `{room_code:"dddddd",password:""|"dddd"}` | 已接受的房间快照 |
| POST | `/v1/call/group/web/device/:deviceId/leave` | `{room_id,assignment_version}` | 已接受的房间快照 |

房间快照保留 `online`、`desired_state`、`state`、`room_id`、`room_code`、`online_count`、`password_set`、`assignment_version`。未知字段可忽略，未知 `state` 必须可见 fallback；`desired_state == joined` 却缺少可原样回传的 `room_id` 或 `assignment_version` 时属于解析失败，不得猜测默认值。设备列表摘要按最多 4 并发加载，单卡失败隔离，generation/请求身份阻止旧结果覆盖新列表。

## 11. TiRTC Flutter SDK 接口与实现约束

### 11.1 SDK 基线

以下依赖是 2026-08-20 的原始设计输入，不是当前候选声明；当前精确版本及 Android/iOS native 闭包见[发布检查表](./release-checklist.md)。

```yaml
dependencies:
  tirtc_flutter: 2.3.1
```

要求 Flutter `>=3.13.0`、Dart `>=3.1.0 <4.0.0`。Android 工程还需按官方文档配置 TiRTC Maven 仓库。执行时以 lock 解析到的 SDK 包内 README、平台依赖声明和同版本官方示例作为运行合同。

### 11.2 固定媒体契约

| 方向 | 类型 | stream ID | 编码/采样 |
|---|---|---:|---|
| 设备 -> App | 音频 | 10 | G.711A，8 kHz 或 16 kHz |
| 设备 -> App | 视频 | 11 | H.264 Annex-B |
| App -> 设备 | 按住说话音频 | 14 | G.711A，默认 8 kHz，可协同升级到 16 kHz |

同一连接内音频和视频不能使用相同 stream ID。输出 `attach`、连接成功后的 `subscribe` 和设备发送帧必须使用一致编号。

### 11.3 初始化与连接映射

| Web 实现 | Flutter 实现 |
|---|---|
| `TiRtc.initialize(TiRtcInitOptions({appId}))` | `await TiRtc.initialize(TiRtcInitOptions(appId: appId))`，endpoint 保持 SDK 默认值 |
| `new TiRtcConn()` | `TiRtcConn()` |
| `TiRtcAudioOutput({streamId:10})` | `TiRtcAudioOutput().attach(connection: conn, streamId: 10)` |
| `TiRtcVideoOutput({streamId:11})` | `TiRtcVideoOutput().attach(connection: conn, streamId: 11)`，页面挂载 `videoOutput.view()` |
| `connect({deviceId,token})` | `conn.connect(remoteId: deviceId, token: token)` |
| `subscribeAudio/Video` | 只在 `TiRtcConnState.connected` 后调用 |
| `TiRtcAudioInput({streamId:14})` | `TiRtcAudioInput` 设置参数后 attach 到 stream 14 |

`connect()` 返回 0 只表示请求已提交，最终成功必须以 `onStateChanged` 进入 `connected` 为准。音频进入 `playing`、视频进入 `rendering` 才分别表示真实播放和出图。

### 11.4 按住说话参数

为兼容当前 Web/设备示例，首期使用：

```dart
const TiRtcAudioInputOptions(
  codec: TiRtcAudioCodec.g711a,
  sampleRate: TiRtcAudioSampleRate.rate8k,
  channels: TiRtcAudioChannelCount.mono,
  aecMode: TiRtcAudioAecMode.enabled,
)
```

官方通用示例使用 16 kHz，但当前 ThingConnect Web 默认 8 kHz，设备参考实现也以 `alaw_8khz` 为默认下行格式。更改到 16 kHz 必须与设备解码链路同步联调，不能只改 App。

### 11.5 资源释放顺序

1. `audioInput.stop()`。
2. `audioInput.detach(connection: conn)`。
3. `audioInput.dispose()`。
4. `conn.unsubscribeVideo(streamId: 11)`。
5. `conn.unsubscribeAudio(streamId: 10)`。
6. `videoOutput.detach()`、`audioOutput.detach()`。
7. `videoOutput.dispose()`、`audioOutput.dispose()`。
8. `conn.disconnect()`、`conn.dispose()`。

异步释放未完成前不得复用已释放对象。重新连接可新建整套会话对象，避免旧回调污染新设备会话。

### 11.6 `endpoint` 字段处理

RTC Token 接口会返回可选 `endpoint`，但该字段可能是 TiRTC 管理 API 地址，并不等同于 Flutter SDK 建立实时连接所需的传输入口。与官方参考工程的默认行为一致，当前生产 App 仅解析并保留该字段，不传给 `TiRtc.initialize`，由 SDK 使用内置默认地址；不在客户端硬编码域名替换规则。Runtime 首次初始化后不允许静默切换 `appId`，配置变化需重启应用重新初始化。

## 12. AI 智能体接口

以下接口均使用 `user_jwt`。`GET /v1/ai/agent?device_id=...` 是 Web HTML 页面，Flutter 不调用该页面，直接调用 JSON API。

### 12.1 角色与设备绑定

| 方法 | 路径 | 请求/说明 |
|---|---|---|
| GET | `/v1/ai/roles` | 当前用户角色列表 |
| GET | `/v1/ai/roles/default` | 系统默认角色详情 |
| POST | `/v1/ai/roles` | 创建角色，body 为 RoleInput |
| GET | `/v1/ai/roles/:id` | 角色详情 |
| PUT | `/v1/ai/roles/:id` | 更新角色，body 为 RoleInput |
| DELETE | `/v1/ai/roles/:id` | 删除角色 |
| GET | `/v1/ai/device/:device_id/role` | `{default_role_id,role_id}` |
| PUT | `/v1/ai/device/:device_id/role` | `{role_id}` |
| DELETE | `/v1/ai/device/:device_id/role` | 解除绑定 |
| GET | `/v1/ai/voices?language=...` | 音色列表；空参数返回全部 |

Web 等价的 RoleInput：

```json
{
  "name": "我的助手",
  "avatar": "",
  "agent_config": {
    "prompt": "你是一个智能助手",
    "welcome_text": "你好！",
    "ali_memory": { "enable": true },
    "ali_rag": { "index_id": "idx_001" },
    "mcp_tools": ["tool_001"],
    "device_plugins": ["plg_001"]
  },
  "service_config": {
    "name": "我的助手",
    "type": "custom-compose",
    "config": {
      "llm": {
        "provider": "ali-llm",
        "provider_params": { "model": "qwen3.5-flash" }
      },
      "tts": {
        "provider": "ali-tts",
        "provider_params": {
          "voice": "voice_001",
          "rate": 1.0,
          "pitch": 1.0
        }
      }
    }
  },
  "user_params": {
    "description": "一句话描述",
    "voice": "voice_001"
  }
}
```

取消知识库关联时，`agent_config.ali_rag` 必须显式发送 `null`，不能直接省略，否则服务端无法区分“不更新”和“清除绑定”。

### 12.2 MCP 工具

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/v1/ai/mcp/tools` | 全局内置 MCP 工具 |
| GET | `/v1/ai/mcp/tools/:id` | 全局工具详情 |
| GET | `/v1/ai/mcp/app-tools` | 当前用户和全局默认的应用级工具 |
| POST | `/v1/ai/mcp/app-tools` | `{config,enabled}` |
| GET | `/v1/ai/mcp/app-tools/:id` | 应用级工具详情 |
| PUT | `/v1/ai/mcp/app-tools/:id` | 更新 `config` 和/或 `enabled` |
| DELETE | `/v1/ai/mcp/app-tools/:id` | 删除工具 |

创建请求：

```json
{
  "config": {
    "name": "my_tool",
    "url": "https://mcp.example.com/sse",
    "description": "自定义工具",
    "type": "sse",
    "authentication": {
      "type": "BearerToken",
      "bearer_token": "***"
    }
  },
  "enabled": true
}
```

### 12.3 设备插件

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/v1/ai/plugins` | 插件列表 |
| POST | `/v1/ai/plugins` | 创建插件 |
| GET | `/v1/ai/plugins/:id` | 插件详情 |
| PUT | `/v1/ai/plugins/:id` | 更新插件 |
| DELETE | `/v1/ai/plugins/:id` | 删除插件 |

请求结构：

```json
{
  "name": "开灯",
  "description": "打开设备灯",
  "action": "turn_on",
  "input_params": [
    {
      "name": "room",
      "type": "string",
      "description": "房间名称",
      "required": true,
      "enum": ["living_room", "bedroom"],
      "default_value": "living_room"
    }
  ],
  "return_params": []
}
```

### 12.4 知识库

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/v1/ai/knowledge/indexes?page=1&page_size=100` | 索引列表 |
| POST | `/v1/ai/knowledge/indexes` | `{name,description}` |
| GET | `/v1/ai/knowledge/indexes/:id` | 索引详情 |
| PUT | `/v1/ai/knowledge/indexes/:id` | `{name?,description?,document_ids?}` |
| DELETE | `/v1/ai/knowledge/indexes/:id` | 删除索引 |
| GET | `/v1/ai/knowledge/indexes/:id/documents?page=1&page_size=100` | 索引文档列表 |
| GET | `/v1/ai/knowledge/files` | 本人上传文件列表 |
| POST | `/v1/ai/knowledge/files` | multipart 字段 `file` |
| DELETE | `/v1/ai/knowledge/files/:id` | 删除本人文件 |

### 12.5 AI 通用错误

| code | 含义 | App 处理 |
|---|---|---|
| `40000` | 参数错误 | 保留表单并定位字段 |
| `40300` | 资源不属于当前用户 | 返回列表并刷新，避免继续编辑 |
| `40400` | 资源不存在 | 提示已删除或默认角色未配置 |
| `42900` | MCP/插件/知识库创建额度已用尽 | 禁止继续创建并展示配额提示 |
| `50200` | AI 云服务不可用或超时 | 保留草稿，允许稍后重试 |
| `50000` | 服务端内部错误 | 通用错误与重试 |

## 13. 联系人接口

全部使用 `user_jwt`。注意 call-server 的业务错误通常仍为 HTTP 200。

| 方法 | 路径 | 请求 | 成功 data |
|---|---|---|---|
| GET | `/v1/call/user/contacts?device_id=...` | Query: 当前用户名下设备 ID | `{contacts:[...]}` |
| GET | `/v1/call/user/contacts/pending` | 无 | `{pending:[...]}` |
| POST | `/v1/call/user/contacts/request` | `{device_id,target_device_id}` | `{status,source}` |
| POST | `/v1/call/user/contacts/respond` | `{id,action:"accept"|"reject"}` | `{status}` |
| PUT | `/v1/call/user/contacts/remark` | `{device_id,peer_id,remark}` | `null` |
| DELETE | `/v1/call/user/contacts/:id` | Path: manual 联系人数字 ID | `null` |

联系人模型：

```json
{
  "id": 12,
  "device_id": "TIRZ00000002",
  "type": "device",
  "remark": "门铃",
  "source": "manual",
  "online": true
}
```

VoIP 联系人还会返回 `wx_open_id/wx_app_id/wx_model_id`，且没有 `online`。

待审批模型：

```json
{
  "id": 15,
  "type": "device",
  "initiator_device": "TIRZ00000002",
  "target_device": "TIRZ00000001",
  "created_at": "2026-07-22T14:00:00+08:00"
}
```

联系人错误：

| code | 含义 |
|---|---|
| `40000` | 参数错误或添加自己 |
| `40205` | 联系人/申请不存在或状态不允许 |
| `40206` | 已是联系人 |
| `40207` | 已有待处理申请 |
| `40209` | 联系人达到上限 |
| `40211` | 同账号 auto 联系人受保护，不允许删除 |
| `40300` | 设备或联系人不属于当前用户 |
| `40400` | 目标设备不存在 |

## 14. Flutter 工程建议

### 14.1 分层

```text
lib/
├── app/                 # 路由、主题、启动与全局依赖
├── core/
│   ├── network/         # API Client、鉴权、错误解析
│   ├── storage/         # 安全 Token 存储
│   ├── rtc/             # TiRTC 会话封装
│   └── widgets/         # 通用加载、空态、错误态、确认框
├── features/
│   ├── auth/
│   ├── devices/
│   ├── live/
│   ├── group_talk/
│   ├── agents/
│   └── contacts/
└── main.dart
```

### 14.2 推荐职责

- `ApiClient`：统一 Base URL、超时、Bearer Header、响应 envelope 和 `401` 处理。
- `SessionRepository`：登录、注册、Token 安全存储、退出登录。
- `DeviceRepository`：配额、列表、绑定、名称、重置、RTC Token。
- `RtcSessionController`：单个实时页面的连接、媒体、对讲和释放状态机。
- `GroupTalkRepository`：设备房间快照与 create/join/leave wire 合同。
- `GroupTalkController`：输入校验、写操作 busy gate、命令快照、单次校验和 assignment 竞态保护。
- `AgentRepository`：角色 CRUD、默认角色、音色和设备绑定。
- `AiResourceRepository`：知识库、文件、MCP 工具，以及设备插件的宽容读取。
- `ContactRepository`：联系人、待审批和变更操作。

状态管理框架由现有团队规范决定；无论使用 Riverpod、Bloc 或其他方案，TiRTC 原生对象都应由页面级 Controller 明确持有和释放，不应序列化进全局状态。

### 14.3 网络超时与重试

- 普通 GET：连接 10 秒、响应 20 秒，可由用户手动重试。
- 普通写请求：不自动重试，避免重复创建/删除；由用户确认后重试。
- 文件上传：使用更长超时并展示进度。
- RTC 连接：展示 15-20 秒连接超时；自动重试最多 1 次，之后交给用户。
- App 不自动重试验证码绑定，因为验证码有效期和 MQTT 授权状态可能已变化。
- 多人对讲 create/join/leave 不自动重试；成功后仅执行一次 GET 校验，设备列表摘要只在首次加载、用户刷新或房间页返回时读取。

## 15. 权限、安全与隐私

### 15.1 客户端权限

- 实时预览本身只需要网络权限。
- 按住说话前申请麦克风权限；SDK 不会替 App 弹权限框。
- 知识库上传需要系统文件选择能力，不要求读取整个相册或文件系统权限。
- 当前 App 不采集本地视频，因此不应申请摄像头权限。

### 15.2 密钥边界

以下内容禁止进入 App 源码、安装包、配置、日志和埋点：

- TiRTC `SecretKeyId`。
- 设备 `device_secret_key/device_key`。
- MQTT 服务密码。
- 内部服务 `X-Internal-Key`。

客户端只接触 `user_jwt`、目标 `device_id` 和服务端签发的短期 `rtc_token`。完整 Token 也不得打印到日志。

### 15.3 敏感字段

- MCP Bearer Token 使用密码输入框，列表不回显明文。
- 密码不进入日志、崩溃报告或埋点。
- 日志仅记录 request ID、接口路径、HTTP 状态、业务 code、设备 ID 和 RTC 错误码。
- 对外分享日志前应进一步脱敏邮箱、OpenID 和可复用 Token。

## 16. 非功能需求

### 16.1 性能

- 设备列表首次可交互时间目标小于 2 秒，不含不可控公网延迟。
- 100 台设备时列表滚动保持流畅，使用懒加载组件。
- 实时页进入后分别记录取 Token、SDK 初始化、连接成功、音频播放、视频首帧耗时。
- 联系人上限默认可达每设备 200，列表必须使用惰性构建。

### 16.2 稳定性

- 重复进入/退出实时页 20 次，不遗留麦克风占用、黑屏渲染对象或旧连接回调。
- App 前后台切换、来电/音频焦点中断、网络切换时状态可恢复或明确失败。
- 接口返回未知字段时兼容；必要字段缺失时给出可诊断错误。

### 16.3 可观察性

开发/测试构建提供诊断页或日志导出，至少包含：

- App 版本、平台和 TiRTC Flutter SDK 版本。
- API Base URL，不包含密钥。
- RTC 状态时间线和错误码。
- 音频输出状态、视频输出状态、对讲输入状态。
- 当前 stream ID 和媒体参数，不记录音视频内容。

## 17. 验收标准

### 17.1 账号

- 可完成登录、注册、找回密码。
- 配置人机验证时能够取得并提交验证票据；未配置时可跳过。
- 发码按钮倒计时 60 秒。
- Token 过期后自动回到登录页，网络断开不误退出。

### 17.2 设备

- 能正确区分加载、空、失败和有数据状态。
- 两种绑定方式均能处理成功和主要错误码。
- 可修改 13 字符以内名称，超长在客户端阻止提交。
- 重置需二次确认，成功后设备从列表消失。

### 17.3 实时音视频

- `DOCS_READY`：当前候选对应的官方文档、lock 解析依赖、包内 README 和同版本示例可定位，版本身份与[发布检查表](./release-checklist.md)一致。
- `INTEGRATED`：SDK、权限、Token 接口和页面代码完成。
- `BUILT`：Android/iOS 目标构建通过。
- `INITIALIZED`：真实设备上 `TiRtc.initialize` 成功。
- `CONNECTED`：连接状态进入 `connected`。
- `MEDIA_PLAYING`：视频状态进入 `rendering` 并看到首帧；音频状态进入 `playing` 并实际出声。
- 对讲输入状态进入 `running`，设备端在 stream 14 收到并播放 G.711A 8 kHz 音频。
- 离开页面后连接、订阅、音频输入和渲染资源全部释放。

### 17.4 智能体

- 可查看默认角色和本人角色，可搜索。
- 可创建、编辑、删除自定义角色并绑定设备。
- 可试听音色并保存语速/音调/模型。
- 可创建知识库、上传文件、关联/取消关联。
- 可管理 MCP 工具和设备插件并将其选入角色。
- 默认资源只读保护和本人资源鉴权正确。

### 17.4-A 多人对讲

- 设备卡摘要加载失败不影响设备主信息，最多 4 并发且旧 generation 不覆盖新列表；从房间页返回后对应摘要更新。
- 无密码/4 位密码建房、6 位房号/可选密码入房和冻结 assignment 二次确认退房可从公开 UI 完成。
- 命令成功与设备实际入房严格区分，每次成功写只校验一次；校验失败保留命令快照且不重复 POST、不轮询。
- 自动化、静态分析和双端构建只证明客户端闭包；至少真实 API 主干与两台设备默认收听/实体键双向发言通过后，才可宣称多人对讲完成。

### 17.5 联系人

- 可切换本人设备并加载完整联系人。
- 同账号联系人自动接受；跨账号申请进入待审批。
- 可审批、改备注和删除 manual 联系人。
- auto 联系人删除时正确提示受保护。
- VoIP 联系人只提供改备注，不显示错误的删除入口。

## 18. 测试用例重点

| 类别 | 必测场景 |
|---|---|
| Auth | 错误密码、邮箱已注册、验证码过期、发码限频、Captcha 加载失败、JWT 过期 |
| Device | 无设备、满配额、设备离线、设备被他人绑定、MAC 冲突、解绑失败 |
| RTC | Token 获取失败、初始化失败、连接超时、设备中途离线、无视频、有视频无音频、首帧慢 |
| Talkback | 首次授权、拒绝、永久拒绝、长按/松开、滑出按钮、App 后台、音频焦点中断 |
| Group Talk | 状态映射/未知 fallback、输入边界、wire body、写后单次 GET、重复提交、assignment 竞态、摘要并发/失败隔离/旧响应、无轮询、真实两设备音频 |
| Agent | 默认角色只读、配额超限、AI 上游 502、删除已绑定角色、清空知识库关联 |
| Upload | 取消选文件、上传中断、重复文件、无权限文件、服务端拒绝大小 |
| Contact | 加自己、目标不存在、重复申请、联系人满、越权审批、删除 auto、VoIP 备注 |
| Lifecycle | 快速进出实时页、连续切换设备、退出登录时仍在对讲、网络 Wi-Fi/蜂窝切换 |

## 19. 已验证事实、待联调项与阻塞项

### 19.1 已验证事实

- 线上 `/devices`、`/bind`、`/contacts` 和智能体编辑页面与本地源码结构一致。
- 2026-08-20 调研基线的 Flutter SDK 2.3.1 已提供连接、远端音视频播放、媒体订阅、视频视图和麦克风对讲能力；当前候选版本见[发布检查表](./release-checklist.md)。
- 2026-09-23 已从 `pubspec.lock` 解析 `tirtc_flutter 2.5.0`，其包内 Android/iOS 声明与 iOS Pod lock 均为 native 2.5.0；该机械闭包仍不替代真机媒体资格。
- 当前 ThingConnect 媒体契约为 stream 10/11/14，视频 H.264，音频 G.711A，对讲默认 8 kHz。
- App 需要调用 user-server、ai-server、call-server，不需要调用设备端 API 或直连 MQTT。
- 当前 Web 智能体头像上传按钮没有实现，不应误列为已有后端能力。

### 19.2 待联调项

- 使用真实账号、在线设备完成 Android/iOS 的 `CONNECTED` 和 `MEDIA_PLAYING` 验证。
- 确认生产环境易盾是否提供 Flutter 原生 SDK；若没有，评审使用平台原生桥接还是受控 WebView。
- Android/iOS 真机初始化、连接、首帧、声音、对讲与释放结果。
- 验证当前设备固件对 stream 14 的 G.711A 8 kHz 解码和扬声器播放。
- 确认 AI 文件上传的实际网关大小限制和允许 MIME。
- 确认是否将 `in_call=true` 提示纳入首期，以及 App 后台时断开还是保活。

### 19.3 当前阻塞项

需求文档阶段无阻塞。真实连接、首帧、声音和对讲验收依赖可用账号、在线设备、服务端配置和目标平台真机，不能由静态源码核验替代。

## 20. 开发前决策清单

1. 首期目标平台是否仅 Android/iOS。
2. 易盾 Flutter 接入方案。
3. 状态管理、路由和网络库的团队标准。
4. `in_call` 的产品提示策略。
5. App 进入后台后的 RTC 断开策略。
6. 知识文件大小、类型和上传进度要求。
7. M1/M2 是否分两个版本发布。

## 21. 参考资料

- [ThingConnect 线上设备页](https://xiaotai.chat/devices)
- [TiRTC Flutter SDK 接入](https://docs.tange.ai/products/tirtc/guides/sdk-integration/flutter.html)
- [TiRTC Flutter API](https://docs.tange.ai/products/tirtc/api-reference/flutter.html)
- [TiRTC 连接设备](https://docs.tange.ai/products/tirtc/guides/connection.html)
- [TiRTC 播放音视频](https://docs.tange.ai/products/tirtc/guides/real-time-audio-video.html)
- [TiRTC 语音对讲](https://docs.tange.ai/products/tirtc/guides/voice-talkback.html)
- [TiRTC 密钥保密要求](https://docs.tange.ai/products/tirtc/security/secret-management.html)
