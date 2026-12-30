# 微信功能地图核对清单

微信源版本为 `tangeai/xiaotai-server@0d44c5b3b3b263cdfba31f6bee0130fdf643574c`，核对 Taro weapp、编译 WXSS、事件和 player。对比 `main@64e46f84e7a974fa7c6dc3cc20a81e980b12d775` 的 10 个文件变化涉及说明文档、H5 离开确认、控制台 CSS、知识库文件组件及检查脚本。知识库文件组件受 H5 条件控制，微信路由和 player 未变化。App 起点为 `a1d00447575ee1a0578ca761d78e2c9d83272327`，页面实现截至 b56f9c094b045c914eb16d3e8fa0afec395eed04。

按原地图顺序记录 18 条路由的 77 个状态，含角色 24 项。定位相对 `lib/features/`，微信依据相对 `thing-connect-client/`。测试列指相关回归文件，路径相对 `test/`，并非整个状态已通过验收。所有真机、微信插件、生产版本和远端读写均未验收。未新增业务 WebView。实时保持原生 TiRTC，测试画面为占位。

本轮按主要差距单列为仍有差异 7 项、缺前置 3 项、组件行为已对齐 28 项、待真机 28 项、平台差异 11 项。组件行为已对齐仅表示本行描述的核心流程已对照模板并在模拟数据下复现。页面样式没有微信实机像素基准，全部 77 项仍需真机同屏核验。离线证据覆盖 74 个 Flutter 状态，缺图为 login1、devices4、recognition3。另有 5 张未登录 H5 实拍，仅供本机对照。

本轮另以微信 bind、room、contacts、roles、recognition、recognition-records 及本机实拍索引核对布局。对应组件图只在本机查看。原清单复核以账号输入与验码、会话页内返回、记录格式、默认展开状态和插件离开确认为范围。授权插件、微信来源参数和 H5 导航不纳入 App 组件通过项。插件离开另见 test/features/agents/role_map_test.dart。

Seed 依据为 `src/domain/tts-config.ts`，副本重试依据为 `src/pages/roles/copy-attempt.ts` 与 `index.tsx`。图表和转写另见 `src/pages/recognition-record/summary.tsx` 与 `src/domain/recognition.ts`。App 的系统文件访问、账号安全存储、扫码与原声播放仍需隔离测试账号和真机。

在仓库根目录运行 `python3 tool/check_views.py` 校验编号、顺序、路由、实现和测试定位。传入原始地图目录作为参数，可额外校验 features.json 和 coverage.json。渲染证据来自匿名组件数据，未上传到仓库。

|view.id|路由|状态|Flutter 文件|符号或界面文案|差异及待验|测试文件|微信依据|
|---|---|---|---|---|---|---|---|
|login0|pages/login/index|登录 / 注册|auth/login_page.dart|LoginPage|【组件行为已对齐】首访按登录标记转注册，协议初始未选。共用账号框接受邮箱、大陆手机号和 +86，切页不传密码，未引入 H5 顶栏|widget_test.dart|src/pages/login/index.tsx:41-122|
|login1|pages/login/index|人机验证|auth/captcha_gateway.dart|WebViewCaptchaGateway|【缺前置】保留既有易盾网关，无感或弹题。微信插件题面、超时与网络环境待真机|features/auth/captcha_gateway_test.dart|src/platform/captcha.weapp.tsx:1-93|
|register0|pages/register/index|验证账号|auth/register_page.dart|RegisterPage|【组件行为已对齐】注册页签共用账号框，英文系统仅邮箱。连续输入数字再接邮箱域名保持焦点，协议勾选后发码|widget_test.dart|src/pages/login/index.tsx:123-142|
|register1|pages/register/index|验证码与设置密码|auth/register_page.dart|_account.masked|【组件行为已对齐】验码、重发与切账号，按规范化账号隔离倒计时与验证码。收件人脱敏，重进需重新勾选协议|widget_test.dart|src/pages/login/index.tsx:240-260|
|register2|pages/register/index|设置密码|auth/register_page.dart|设置密码|【待真机】双密码与注册令牌，改账号清空密码。实发短信未测|widget_test.dart|src/pages/login/index.tsx:217-225|
|forgot-password0|pages/forgot-password/index|找回密码|auth/reset_password_page.dart|ResetPasswordPage|【组件行为已对齐】找回和我的修改密码共用账号、验证码、密码、确认密码四框，同页返回及切换账号隔离有回归。未传微信来源参数|widget_test.dart|src/pages/login/index.tsx:93-116|
|legal0|pages/legal/index|协议正文|auth/legal_agreement.dart|showAgreement|【组件行为已对齐】协议和隐私从账号或登录页进入独立正文页，可返回原页面。App 本地条款版本需业务核对|widget_test.dart|src/pages/legal/index.tsx:1-12|
|devices0|pages/devices/index|我的设备|devices/device_card.dart|DeviceCard|【平台差异】375基准按宽度缩放。微信通话缺席，保留独立多人对讲与实时查看，长名折叠|widget_test.dart|src/pages/devices/index.tsx:40-111|
|devices1|pages/devices/index|更多操作|devices/device_card.dart|_showActionSheet|【平台差异】更多底表按分享身份隐藏邀请和管理，不提供微信通话授权|features/devices/device_card_test.dart|src/pages/devices/index.tsx:271-294|
|devices2|pages/devices/index|设置或修改设备名称|devices/device_list_page.dart|_RenameDeviceDialog|【平台差异】13个码点校验，失败留在底表，微信授权说明不适用|widget_test.dart|src/pages/devices/index.tsx:157-175|
|devices3|pages/devices/index|设备信息|devices/device_card.dart|_showDeviceInformation|【待真机】能力折叠与复制，受邀隐藏敏感信息，固件字段依实际响应|widget_test.dart|src/components/device-info.tsx:1-19|
|devices4|pages/devices/index|授权与通话|devices/device_card.dart|device-live-action|【缺前置】微信专属，缺微信身份与通话插件。App仅保留独立实时和对讲入口，不能授权来电|features/devices/device_card_test.dart|src/pages/devices/index.tsx:126-146|
|devices5|pages/devices/index|解绑与退出|devices/device_list_page.dart|解绑设备|【平台差异】主人二次确认后走重置，无法确认微信侧授权清理，未操作真实设备|widget_test.dart|src/pages/devices/index.tsx:177-209|
|devices6|pages/devices/index|名称已保存|devices/device_list_page.dart|设备名称已保存|【平台差异】局部提示代替微信来电名称提示，不具备微信授权上下文|widget_test.dart|src/pages/devices/index.tsx:171-175|
|devices7|pages/devices/index|退出分享|devices/device_list_page.dart|退出分享|【待真机】受邀确认后按分享ID退出，缺失ID拒绝执行。端到端权限待验|widget_test.dart|src/pages/devices/index.tsx:182-207|
|devices8|pages/devices/index|放弃修改|devices/device_list_page.dart|放弃修改|【组件行为已对齐】取消与系统返回均保护未保存名称，保存中禁退|widget_test.dart|src/components/use-sheet-dismiss.tsx:1-16|
|bind0|pages/bind/index|绑定码|devices/bind_device_page.dart|_CodeBindPanel|【仍有差异】六格共用一个原生输入框，支持粘贴和删除，获取说明默认折叠，保留额度检查。仅同账号会话失效重登后返回空表单，不缓存扫码结果|widget_test.dart|src/pages/bind/index.tsx:12-55|
|bind1|pages/bind/index|设备 ID|devices/bind_device_page.dart|_IdBindPanel|【待真机】设备ID及相机扫描，摄像头授权、拒绝和实际识别待验|features/devices/device_id_scanner_page_test.dart|src/pages/bind/index.tsx:16-48|
|device-sharing0|pages/device-sharing/index|生成一次性二维码|devices/device_sharing.dart|saveCode|【待真机】更多菜单打开一次码底表，显示设备名及有效期。系统文件保存和跨端扫码待验|features/devices/map_views_test.dart|src/pages/devices/index.tsx:279-293|
|device-sharing1|pages/device-sharing/index|管理分享|devices/device_sharing.dart|已分享给|【组件行为已对齐】更多菜单打开管理底表，按已领取和待领取分组，含空态与重载|features/devices/map_views_test.dart|src/pages/devices/index.tsx:280-293|
|device-sharing2|pages/device-sharing/index|撤销访问|devices/device_sharing.dart|撤销访问|【待真机】已领取用撤销确认，取消无请求，实际撤销待隔离账号|features/devices/map_views_test.dart|src/components/device-sharing.tsx:196-215|
|device-sharing3|pages/device-sharing/index|取消邀请|devices/device_sharing.dart|取消邀请|【待真机】待领取确认作废，取消无请求，二维码跨端失效待验|features/devices/map_views_test.dart|src/components/device-sharing.tsx:196-215|
|device-share0|pages/device-share/index|领取中与失效|devices/device_sharing.dart|ClaimPage|【平台差异】登录后扫码进入，领取失败按错误码重试或返回。无微信冷启动携参恢复|features/devices/map_views_test.dart|src/pages/device-share/index.tsx:24-124|
|account0|pages/account/index|我的账号|devices/device_list_page.dart|_Profile|【组件行为已对齐】记录、改密、协议及退出顺序一致。账号请求失败可重试|widget_test.dart|src/pages/account/index.tsx:12-36|
|account1|pages/account/index|退出登录|devices/device_list_page.dart|_signOut|【组件行为已对齐】确认保留绑定，清登录凭据，不清首次成功标记|widget_test.dart|src/pages/account/index.tsx:23-29|
|contacts0|pages/contacts/index|联系人|contacts/contact_page.dart|_contactSlivers|【组件行为已对齐】搜索和来源切换在列表上方，计数旁可添加，来源在行右侧，联系人先于审批。访客不可申请、审核、删除和修改VoIP|features/contacts/contact_page_test.dart|src/pages/contacts/index.tsx:38-66|
|contacts1|pages/contacts/index|添加联系人|contacts/contact_page.dart|_AddContactSheet|【组件行为已对齐】添加底表提交申请，保留App当前设备选择和刷新|features/contacts/contact_page_test.dart|src/pages/contacts/index.tsx:73-90|
|contacts2|pages/contacts/index|备注与删除|contacts/contact_page.dart|_RemarkDialog|【组件行为已对齐】整行和更多均打开备注底表，保留 64 字限制，删除按管理和来源权限显示|features/contacts/contact_page_test.dart|src/pages/contacts/index.tsx:74-99|
|contacts3|pages/contacts/index|删除联系人|contacts/contact_page.dart|删除联系人？|【待真机】手动联系人删除前确认，取消回备注底表，自动关联和访客禁删，双端同步待验|features/contacts/contact_page_test.dart|src/pages/contacts/index.tsx:93-98|
|room0|pages/room/index|创建或加入|group_talk/group_talk_page.dart|_createRoom|【组件行为已对齐】浅灰分段栏，白色选中块。创建、加入互斥切换，切换清除密码。手机不代替设备入房|features/group_talk/group_talk_page_test.dart|src/pages/room/index.tsx:12-44|
|room1|pages/room/index|当前房间|group_talk/group_talk_page.dart|房间号|【待真机】当前房号、设备状态与刷新，指令后校验，硬件同步待验|features/group_talk/group_talk_controller_test.dart|src/pages/room/index.tsx:16-40|
|room2|pages/room/index|加入房间|group_talk/group_talk_page.dart|_joinRoom|【待真机】加入标签固定显示六位房号和可选四位密码。实机房间入会待验|features/group_talk/group_talk_page_test.dart|src/pages/room/index.tsx:17-43|
|room3|pages/room/index|退出房间|group_talk/group_talk_page.dart|_confirmLeave|【待真机】冻结目标房间后确认退出，失败刷新，未实际退房|features/group_talk/group_talk_page_test.dart|src/pages/room/index.tsx:21-34|
|history0|pages/history/index|会话列表|devices/device_activity.dart|ActivityPage.conversations|【组件行为已对齐】每页 10 条，刷新当前页，详情返回保留页码和滚动位置。时间使用本地年月日时分秒，标点随 App 格式|features/devices/map_views_test.dart|src/pages/history/index.tsx:16-31|
|history1|pages/history/index|单条会话|devices/device_activity.dart|showEntry|【组件行为已对齐】会话页内切换，区分用户与助手。读失败可重试，取消删除留在详情，系统返回及返回列表保留原列表位置|features/devices/map_views_test.dart|src/pages/history/index.tsx:26-48|
|history2|pages/history/index|删除会话|devices/device_activity.dart|删除会话|【待真机】取消留在详情，确认后刷新当前页，末条删除回上一页。远端删除和失败恢复待联调|features/devices/map_views_test.dart|src/pages/history/index.tsx:34-45|
|playback0|pages/playback/index|微信容器|live/live_page.dart|LivePage|【平台差异】原生连接态替代微信容器，无新增WebView|features/live/live_page_test.dart|src/pages/playback/index.tsx:14-31|
|playback1|pages/playback/index|内嵌播放器|live/live_page.dart|_controller.buildVideoView()|【平台差异】原生TiRTC视图、按住说话、静音及控制。图为模拟视频面，首帧、后台、释放待双端|features/live/live_page_test.dart|player/main.tsx:18-78|
|playback2|pages/playback/index|会话失效|auth/session_controller.dart|handleUnauthorized|【平台差异】模拟实时页等待令牌时触发失效，回登录并提示。重登不自动建立音视频连接|widget_test.dart|src/assets/web/js/mini-program-page.js:1-71|
|playback3|pages/playback/index|控制配置|live/control_editor.dart|ControlEditor|【待真机】原生控制设置独立页，修改槽位与保存，真实设备能力待验|features/live/wheel_test.dart|player/control-drawer.tsx:1-181|
|playback4|pages/playback/index|确认硬件动作|live/hardware_controls.dart|key.confirm|【待真机】硬件确认与按住互斥，扇区和松开回归不代表执行真实命令|features/live/wheel_test.dart|player/control-panel.tsx:1-178|
|playback5|pages/playback/index|恢复设备默认|live/control_editor.dart|确定恢复设备默认配置|【待真机】恢复前确认，配置差异有回归，实际回执未验|features/live/wheel_test.dart|player/control-drawer.tsx:45-90|
|recognition0|pages/recognition/index|识别设置|devices/device_activity.dart|RecognitionPage|【仍有差异】记录入口与说明卡在声音、会议和识图分组上方，固件提示、自动保存、版本冲突重载。受邀维持 App 声音权限，未放开微信可用的非主人识图|features/devices/map_views_test.dart|src/pages/recognition/index.tsx:23-78|
|recognition1|pages/recognition/index|声音类型排序|devices/device_activity.dart|上移一位|【待真机】可用声音类型支持拖动与点按移动，保留其他槽位。回归覆盖主人及受邀点按保存与冲突，拖动待真机|features/devices/map_views_test.dart|src/components/recognition-types.tsx:1-115|
|recognition2|pages/recognition/index|微信提醒与接收人|devices/reminders.dart|ReminderSettings|【平台差异】支持间隔和1、5、10分钟快捷值。接收授权仍需微信|features/devices/map_views_test.dart|src/components/alarm-subscription.tsx:1-197|
|recognition3|pages/recognition/index|替换接收微信|devices/reminders.dart|请在微信小程序|【缺前置】微信专属，无接收微信身份绑定能力，不能替换接收人|features/devices/map_views_test.dart|src/components/alarm-subscription.tsx:132-160|
|notifications0|pages/notifications/index|提醒卡|devices/reminders.dart|AlertPage|【待真机】按引用展示提醒和设置入口。微信消息和系统推送唤起待接入|features/devices/map_views_test.dart|src/pages/notifications/index.tsx:18-63|
|recognition-records0|pages/recognition-records/index|记录列表|devices/device_activity.dart|ActivityPage.records|【组件行为已对齐】分类与筛选刷新后显示 AI 声明。记录摘要含类型、状态、设备、时间、告警及媒体信息。大小按 B、KB、MB 显示，后两者保留一位小数。统一本地日期时间和分秒、时分秒时长|features/devices/map_views_test.dart|src/pages/recognition-records/index.tsx:37-119|
|recognition-records1|pages/recognition-records/index|展开筛选|devices/device_activity.dart|清空筛选|【组件行为已对齐】白卡内按设备、状态、起止日期排列，仅会议显示时长，结束边界次日本地零点，实际时区待验|features/devices/map_views_test.dart|src/domain/recognition.ts:370-389|
|recognition-record0|pages/recognition-record/index|声音检测|devices/device_activity.dart|异常告警|【组件行为已对齐】声音结果和告警在底表，签名媒体按能力展示，真机播放未验|features/devices/map_views_test.dart|src/pages/recognition-record/index.tsx:29-74|
|recognition-record1|pages/recognition-record/index|会议纪要|devices/device_activity.dart|class _Brief|【仍有差异】纪要按标题、分区、卡片、加粗、表格和指标条渲染。部分流程与层级图按文本展示，PDF 及原声导出待真机|features/devices/map_views_test.dart|src/pages/recognition-record/index.tsx:76-235|
|recognition-record2|pages/recognition-record/index|逐字稿|devices/device_activity.dart|_Transcript|【待真机】逐句时间和发言人、分页复制，原声有权限且未过期时支持定位。真实音频定位待测|features/devices/map_views_test.dart|src/pages/recognition-record/transcript.tsx:1-94|
|recognition-record3|pages/recognition-record/index|识图详情|devices/recognition_gallery.dart|RecognitionGallery|【待真机】识图详情显示提问、图片网格、过期状态和结果。图为未取签状态，未加载实拍媒体|features/devices/gallery_test.dart|src/pages/recognition-record/vision.tsx:1-531|
|roles0|pages/roles/index|角色库|agents/agent_workspace_page.dart|_AgentRoleList|【组件行为已对齐】数量与搜索同排，行内副本、导出，右侧切换，绑定需确认并再读设备状态，宽屏保留双栏|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:35-63|
|roles1|pages/roles/index|访客角色|devices/device_list_page.dart|当前使用的角色|【待真机】访客仅显示当前角色摘要，不进入编辑器，真实受邀账号待测|widget_test.dart|src/pages/roles/index.tsx:35-38|
|roles2|pages/roles/index|创建副本与导出|agents/role_import.dart|创建副本|【仍有差异】从角色行直接创建副本或导出。复用导入凭据补填、预览及显式保存，未联调云端副本|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:74-155|
|roles3|pages/roles/index|角色编辑|agents/agent_editor_page.dart|AgentEditorPane|【组件行为已对齐】角色、模型与记忆、扩展能力三标签。语音和三类资源初始收起，跨标签保持草稿，顶部保存，导入独占一行，名称地域并排|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:157-226|
|roles4|pages/roles/index|类型与语音|agents/role_types.dart|RoleTypes|【待真机】角色类型按音色与模型匹配，CosyVoice 与 Seed 分开读写及校验。Seed 音频参数和跨供应商清理有回归，实际试听待验|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:40-79|
|roles5|pages/roles/index|模型与记忆|agents/agent_controllers.dart|supportedModels|【待真机】沿用基础、通义及豆包模型、长期记忆，切供应商不复用原参数，线上可用性待验|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:118-134|
|roles6|pages/roles/index|扩展能力|agents/agent_editor_page.dart|视频识别|【仍有差异】扩展页集中视频、随机欢迎语及三类资源，折叠显示已选数。继续用独立资源管理页，不显示可能含密钥的原始配置|features/agents/agent_workspace_page_test.dart|src/pages/roles/editor.tsx:134-158|
|roles7|pages/roles/index|导入角色配置|agents/role_import.dart|RoleImport|【平台差异】系统JSON文件选择、256KiB与凭据字段校验、预览。非微信聊天文件|features/devices/parity_test.dart|src/pages/roles/index.tsx:261-329|
|roles8|pages/roles/index|知识库|agents/knowledge_page.dart|_KnowledgeIndexDialog|【仍有差异】名称描述和文档关联分步管理，保留上传重试，无直接多行ID输入|features/agents/ai_resource_pages_test.dart|src/pages/roles/resource-editor.tsx:1-116|
|roles9|pages/roles/index|MCP 工具|agents/mcp_tools_page.dart|_McpEditorDialog|【待真机】传输、认证、启用和校验，令牌不回填。运行时开关与服务部署待核|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:117-169|
|roles10|pages/roles/index|设备插件|agents/plugin_editor.dart|PluginEditor|【待真机】插件增改删、输入和返回参数及格式校验。修改离开确认及创建有组件测试，编辑删除待联调|features/agents/role_map_test.dart|src/pages/roles/resource-editor.tsx:35-115|
|roles11|pages/roles/index|插件说明|agents/device_plugins_page.dart|_DevicePluginDetailSheet|【组件行为已对齐】插件底板展示动作与可折叠长说明，输入与返回参数用两列表格展示，未知字段保留|features/agents/ai_resource_pages_test.dart|src/pages/roles/plugin-documentation.tsx:1-64|
|roles12|pages/roles/index|切换 AI 角色|agents/agent_workspace_page.dart|切换 AI 角色|【组件行为已对齐】列表直接切换及保存后绑定共用控制器，确认后重读设备绑定。宽屏脏草稿禁止直接切换|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:231-238|
|roles13|pages/roles/index|导出角色配置|agents/agent_workspace_page.dart|导出角色配置|【待真机】确认范围后请求文件并走系统保存，未验证iOS与Android落盘|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:240-255|
|roles14|pages/roles/index|确认已核对副本|agents/agent_workspace_page.dart|确认已核对副本|【仍有差异】创建前用安全存储按账号标记，结果不明刷新列表并要求核对。未存名称或草稿，无法自动比名。重建实例有测试，系统冷启动待验|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:134-155|
|roles15|pages/roles/index|修改尚未保存|agents/agent_editor_page.dart|放弃未保存修改|【组件行为已对齐】角色返回、宽屏切换、导入离开均保护草稿。插件有修改时返回需确认，取消保留参数，确认放弃后退出。草稿未持久化|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:179-189|
|roles16|pages/roles/index|保存角色|agents/agent_editor_page.dart|保存角色|【待真机】编辑覆盖前确认，保存期锁定绑定及删除，新建另走创建|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:192-225|
|roles17|pages/roles/index|删除角色|agents/agent_editor_page.dart|删除角色|【待真机】不可恢复提示及重新读取设备绑定，未连接线上角色|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:331-343|
|roles18|pages/roles/index|从草稿移除关联|agents/role_import.dart|从草稿移除关联|【组件行为已对齐】导入关联移除后重新预览。知识库更换和清除、工具与插件解除关联均有确认及目录校验|features/devices/parity_test.dart|src/pages/roles/index.tsx:305-325|
|roles19|pages/roles/index|切换类型时处理设定|agents/role_types.dart|保留我的设定|【组件行为已对齐】选择保留或用新默认值，取消不改草稿，保留路径有测试|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:42-54|
|roles20|pages/roles/index|恢复默认设定|agents/role_types.dart|恢复默认设定|【组件行为已对齐】已选类型可确认恢复，按目录修订号更新，旧角色不自动推测类型|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:55-62|
|roles21|pages/roles/index|管理工具|agents/mcp_tools_page.dart|_openTool|【组件行为已对齐】可写自建工具打开编辑和删除底板。公共及来源不明工具仅可查看|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:117-123|
|roles22|pages/roles/index|公共工具详情|agents/mcp_tools_page.dart|_McpDetailDialog|【组件行为已对齐】公共工具只读，来源不明不开放写操作|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:35-44|
|roles23|pages/roles/index|删除资源|agents/mcp_tools_page.dart|删除 MCP 工具？|【待真机】知识库、MCP 与插件分别确认删除。图为自建 MCP，引用冲突及配额待联调|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:89-99|
