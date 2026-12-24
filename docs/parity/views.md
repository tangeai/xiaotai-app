# 微信功能地图核对清单

微信源版本为 `tangeai/xiaotai-server@0d44c5b3b3b263cdfba31f6bee0130fdf643574c`，核对 Taro weapp、编译 WXSS、事件和 player。后续 `f538e4d7efe4f3273f580ae41584d99b0ce5fa49` 仅改说明文档。App 起点为 `a1d00447575ee1a0578ca761d78e2c9d83272327`，页面实现截至 `81f7e8785d24a677cb79d8b7a8f4bcfe50538db2`。

按原地图顺序记录 18 条路由的 77 个状态，含角色 24 项。定位相对 `lib/features/`，微信依据相对 `thing-connect-client/`。测试列指相关回归文件，路径相对 `test/`，并非整个状态已通过验收。所有真机、微信插件、生产版本和远端读写均未验收。未新增业务 WebView。实时保持原生 TiRTC，测试画面为占位。

在仓库根目录运行 `python3 tool/check_views.py` 校验编号、顺序、路由、实现和测试定位。传入原始地图目录作为参数，可额外校验 features.json 和 coverage.json。渲染证据来自匿名组件数据，未上传到仓库。

|view.id|路由|状态|Flutter 文件|符号或界面文案|差异及待验|测试文件|微信依据|
|---|---|---|---|---|---|---|---|
|login0|pages/login/index|登录 / 注册|auth/login_page.dart|LoginPage|首访按登录标记转注册，协议初始未选。App分邮箱和手机号，切页不传密码|widget_test.dart|src/pages/login/index.tsx:41-122|
|login1|pages/login/index|人机验证|auth/captcha_gateway.dart|WebViewCaptchaGateway|保留既有易盾网关，无感或弹题。微信插件题面、超时与网络环境待真机|features/auth/captcha_gateway_test.dart|src/platform/captcha.weapp.tsx:1-93|
|register0|pages/register/index|验证账号|auth/register_page.dart|验证账号|首次进入和去登录已接通，英文环境限制手机号注册|app/responsive_accessibility_test.dart|src/pages/login/index.tsx:123-142|
|register1|pages/register/index|验证码与设置密码|auth/register_page.dart|_account.masked|验码、重发与切账号，收件人脱敏。重进需重新勾选协议|widget_test.dart|src/pages/login/index.tsx:240-260|
|register2|pages/register/index|设置密码|auth/register_page.dart|设置密码|双密码与注册令牌，改账号清空密码。实发短信未测|widget_test.dart|src/pages/login/index.tsx:217-225|
|forgot-password0|pages/forgot-password/index|找回密码|auth/reset_password_page.dart|ResetPasswordPage|找回及我的修改密码复用页面，返回倒计时有回归，未传入微信来源参数|widget_test.dart|src/pages/login/index.tsx:93-116|
|legal0|pages/legal/index|协议正文|auth/legal_agreement.dart|showAgreement|本地协议滚动底表，非微信独立路由，协议版本需业务核对|widget_test.dart|src/pages/legal/index.tsx:1-12|
|devices0|pages/devices/index|我的设备|devices/device_card.dart|DeviceCard|375基准按宽度缩放。微信通话缺席，保留独立多人对讲与实时查看，长名折叠|widget_test.dart|src/pages/devices/index.tsx:40-111|
|devices1|pages/devices/index|更多操作|devices/device_card.dart|_showActionSheet|更多底表按分享身份隐藏邀请和管理，不提供微信通话授权|features/devices/device_card_test.dart|src/pages/devices/index.tsx:271-294|
|devices2|pages/devices/index|设置或修改设备名称|devices/device_list_page.dart|_RenameDeviceDialog|13个码点校验，失败留在底表，微信授权说明不适用|widget_test.dart|src/pages/devices/index.tsx:157-175|
|devices3|pages/devices/index|设备信息|devices/device_card.dart|_showDeviceInformation|能力折叠与复制，受邀隐藏敏感信息，固件字段依实际响应|widget_test.dart|src/components/device-info.tsx:1-19|
|devices4|pages/devices/index|授权与通话|devices/device_card.dart|device-live-action|微信专属，缺微信身份与通话插件。App仅保留独立实时和对讲入口，不能授权来电|features/devices/device_card_test.dart|src/pages/devices/index.tsx:126-146|
|devices5|pages/devices/index|解绑与退出|devices/device_list_page.dart|解绑设备|主人二次确认后走重置，无法确认微信侧授权清理，未操作真实设备|features/devices/device_controllers_test.dart|src/pages/devices/index.tsx:177-209|
|devices6|pages/devices/index|名称已保存|devices/device_list_page.dart|设备名称已保存|局部提示代替微信来电名称提示，不具备微信授权上下文|features/devices/device_controllers_test.dart|src/pages/devices/index.tsx:171-175|
|devices7|pages/devices/index|退出分享|devices/device_list_page.dart|退出分享|受邀确认后按分享ID退出，缺失ID拒绝执行。端到端权限待验|features/devices/device_services_test.dart|src/pages/devices/index.tsx:182-207|
|devices8|pages/devices/index|放弃修改|devices/device_list_page.dart|放弃修改|取消与系统返回均保护未保存名称，保存中禁退|widget_test.dart|src/components/use-sheet-dismiss.tsx:1-16|
|bind0|pages/bind/index|绑定码|devices/bind_device_page.dart|_CodeBindPanel|六位单输入框，三分钟提示，仍保留App步骤说明与额度检查|widget_test.dart|src/pages/bind/index.tsx:12-55|
|bind1|pages/bind/index|设备 ID|devices/bind_device_page.dart|_IdBindPanel|设备ID及相机扫描，摄像头授权、拒绝和实际识别待验|features/devices/device_id_scanner_page_test.dart|src/pages/bind/index.tsx:16-48|
|device-sharing0|pages/device-sharing/index|生成一次性二维码|devices/device_sharing.dart|saveCode|独立页显示一次码及过期时间，使用系统文件保存，未验相册和跨端扫码|features/devices/map_views_test.dart|src/pages/devices/index.tsx:279-293|
|device-sharing1|pages/device-sharing/index|管理分享|devices/device_sharing.dart|已分享给|按已领取和待领取分组，空态和重载，保留独立页|features/devices/map_views_test.dart|src/pages/devices/index.tsx:280-293|
|device-sharing2|pages/device-sharing/index|撤销访问|devices/device_sharing.dart|撤销访问|已领取用撤销确认，取消无请求，实际撤销待隔离账号|features/devices/map_views_test.dart|src/components/device-sharing.tsx:196-215|
|device-sharing3|pages/device-sharing/index|取消邀请|devices/device_sharing.dart|取消邀请|待领取确认作废，取消无请求，二维码跨端失效待验|features/devices/map_views_test.dart|src/components/device-sharing.tsx:196-215|
|device-share0|pages/device-share/index|领取中与失效|devices/device_sharing.dart|ClaimPage|登录后扫码进入，领取失败按错误码重试或返回。无微信冷启动携参恢复|features/devices/map_views_test.dart|src/pages/device-share/index.tsx:24-124|
|account0|pages/account/index|我的账号|devices/device_list_page.dart|_Profile|记录、改密、协议及退出顺序一致。账号请求失败可重试|widget_test.dart|src/pages/account/index.tsx:12-36|
|account1|pages/account/index|退出登录|devices/device_list_page.dart|_signOut|确认保留绑定，清登录凭据，不清首次成功标记|widget_test.dart|src/pages/account/index.tsx:23-29|
|contacts0|pages/contacts/index|联系人|contacts/contact_page.dart|_contactSlivers|名称和ID搜索、来源切换、联系人先于审批。访客不可申请、审核、删除和修改VoIP|features/contacts/contact_page_test.dart|src/pages/contacts/index.tsx:38-66|
|contacts1|pages/contacts/index|添加联系人|contacts/contact_page.dart|_AddContactSheet|添加底表提交申请，保留App当前设备选择和刷新|features/contacts/contact_page_test.dart|src/pages/contacts/index.tsx:73-90|
|contacts2|pages/contacts/index|备注与删除|contacts/contact_page.dart|_RemarkDialog|备注与删除从菜单分开进入，64字上限。非微信合并底表|features/contacts/contact_controller_test.dart|src/pages/contacts/index.tsx:74-99|
|contacts3|pages/contacts/index|删除联系人|contacts/contact_page.dart|_deleteContact|手动联系人二次确认，自动关联和访客禁删，双方同步待验|features/contacts/contact_controller_test.dart|src/pages/contacts/index.tsx:93-98|
|room0|pages/room/index|创建或加入|group_talk/group_talk_page.dart|_createRoom|创建和加入表单上下排列，设备实体键发言，手机不入房|features/group_talk/group_talk_page_test.dart|src/pages/room/index.tsx:12-44|
|room1|pages/room/index|当前房间|group_talk/group_talk_page.dart|房间号|当前房号、设备状态与刷新，指令后校验，硬件同步待验|features/group_talk/group_talk_controller_test.dart|src/pages/room/index.tsx:16-40|
|room2|pages/room/index|加入房间|group_talk/group_talk_page.dart|_joinRoom|六位号和可选四位密码，未采用微信互斥标签|features/group_talk/group_talk_page_test.dart|src/pages/room/index.tsx:17-43|
|room3|pages/room/index|退出房间|group_talk/group_talk_page.dart|_confirmLeave|冻结目标房间后确认退出，失败刷新，未实际退房|features/group_talk/group_talk_page_test.dart|src/pages/room/index.tsx:21-34|
|history0|pages/history/index|会话列表|devices/device_activity.dart|ActivityPage.conversations|AI声明及刷新，分页累计加载替代上下页，时间沿用接口值|features/devices/map_views_test.dart|src/pages/history/index.tsx:16-31|
|history1|pages/history/index|单条会话|devices/device_activity.dart|showEntry|携带会话引用打开底表，用户和助手区分，关闭回列表|features/devices/map_views_test.dart|src/pages/history/index.tsx:26-48|
|history2|pages/history/index|删除会话|devices/device_activity.dart|删除会话|取消不删，确认后从第一页刷新。取消返回列表而非详情|features/devices/map_views_test.dart|src/pages/history/index.tsx:34-45|
|playback0|pages/playback/index|微信容器|live/live_page.dart|LivePage|原生连接态替代微信容器，无新增WebView|features/live/live_page_test.dart|src/pages/playback/index.tsx:14-31|
|playback1|pages/playback/index|内嵌播放器|live/live_page.dart|_VideoSurface|原生TiRTC视图、按住说话、静音及控制。图为模拟视频面，首帧、后台、释放待双端|features/live/live_page_test.dart|player/main.tsx:18-78|
|playback2|pages/playback/index|会话失效|auth/session_controller.dart|handleUnauthorized|失效按会话代次退出并经路由回登录，不使用微信嵌入页重登|features/auth/session_controller_test.dart|src/assets/web/js/mini-program-page.js:1-71|
|playback3|pages/playback/index|控制配置|live/control_editor.dart|ControlEditor|原生控制设置独立页，修改槽位与保存，真实设备能力待验|features/devices/parity_test.dart|player/control-drawer.tsx:1-181|
|playback4|pages/playback/index|确认硬件动作|live/hardware_controls.dart|key.confirm|硬件确认与按住互斥，扇区和松开回归不代表执行真实命令|features/live/wheel_test.dart|player/control-panel.tsx:1-178|
|playback5|pages/playback/index|恢复设备默认|live/control_editor.dart|确定恢复设备默认配置|恢复前确认，配置差异有回归，实际回执未验|features/devices/parity_test.dart|player/control-drawer.tsx:45-90|
|recognition0|pages/recognition/index|识别设置|devices/device_activity.dart|RecognitionPage|类型目录和版本冲突重载，按可见权限限制，未完全按微信三组分区|features/devices/map_views_test.dart|src/pages/recognition/index.tsx:23-78|
|recognition1|pages/recognition/index|声音类型排序|devices/device_activity.dart|上移一位|主人上下移位并手动保存顺序，未做拖拽和访客排序|features/devices/map_views_test.dart|src/components/recognition-types.tsx:1-115|
|recognition2|pages/recognition/index|微信提醒与接收人|devices/reminders.dart|ReminderSettings|支持间隔和1、5、10分钟快捷值。接收授权仍需微信|features/devices/map_views_test.dart|src/components/alarm-subscription.tsx:1-197|
|recognition3|pages/recognition/index|替换接收微信|devices/reminders.dart|请在微信小程序|微信专属，无接收微信身份绑定能力，不能替换接收人|features/devices/map_views_test.dart|src/components/alarm-subscription.tsx:132-160|
|notifications0|pages/notifications/index|提醒卡|devices/reminders.dart|AlertPage|按引用展示提醒和设置入口。微信消息和系统推送唤起待接入|features/devices/map_views_test.dart|src/pages/notifications/index.tsx:18-63|
|recognition-records0|pages/recognition-records/index|记录列表|devices/device_activity.dart|ActivityPage.records|类型标签、AI声明、刷新和游标加载，摘要卡仍简化|features/devices/map_views_test.dart|src/pages/recognition-records/index.tsx:37-119|
|recognition-records1|pages/recognition-records/index|展开筛选|devices/device_activity.dart|清空筛选|设备、状态、时长、起止日期，结束边界次日本地零点，实际时区待验|features/devices/map_views_test.dart|src/domain/recognition.ts:370-389|
|recognition-record0|pages/recognition-record/index|声音检测|devices/device_activity.dart|异常告警|声音结果和告警在底表，签名媒体按能力展示，真机播放未验|features/devices/map_views_test.dart|src/pages/recognition-record/index.tsx:29-74|
|recognition-record1|pages/recognition-record/index|会议纪要|devices/recognition_media.dart|导出原声|结构化总结转文本、PDF和原声导出。缺富文档样式和真机文件验证|features/devices/parity_test.dart|src/pages/recognition-record/index.tsx:76-235|
|recognition-record2|pages/recognition-record/index|逐字稿|devices/device_activity.dart|_Transcript|展开逐字稿，加载更多、按说话人显示和复制已加载段落，未联动音频定位|features/devices/map_views_test.dart|src/pages/recognition-record/transcript.tsx:1-94|
|recognition-record3|pages/recognition-record/index|识图详情|devices/recognition_gallery.dart|RecognitionGallery|三列缩略图与单图取签，提问和结果在详情底表。无实拍媒体|features/devices/gallery_test.dart|src/pages/recognition-record/vision.tsx:1-531|
|roles0|pages/roles/index|角色库|agents/agent_workspace_page.dart|_AgentRoleList|搜索与创建，配置操作在每行菜单，切换从编辑页进入，宽屏双栏|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:35-63|
|roles1|pages/roles/index|访客角色|devices/device_list_page.dart|当前使用的角色|访客仅显示当前角色摘要，不进入编辑器，真实受邀账号待测|features/devices/device_card_test.dart|src/pages/roles/index.tsx:35-38|
|roles2|pages/roles/index|创建副本与导出|agents/role_import.dart|创建副本|导出文档复用凭据补填、预览和另存，增加显式保存，凭据与云端复制未联调|features/devices/parity_test.dart|src/pages/roles/index.tsx:74-155|
|roles3|pages/roles/index|角色编辑|agents/agent_editor_page.dart|AgentEditorPane|名称、地域、描述及设定，分段滚动替代三标签，保存位于底部|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:157-226|
|roles4|pages/roles/index|类型与语音|agents/role_types.dart|RoleTypes|类型和语音搜索、试听。仅列匹配CosyVoice的类型，Seed语速和音调单位未适配|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:40-79|
|roles5|pages/roles/index|模型与记忆|agents/agent_controllers.dart|supportedModels|沿用基础、通义及豆包模型、长期记忆，切供应商不复用原参数，线上可用性待验|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:118-134|
|roles6|pages/roles/index|扩展能力|agents/agent_editor_page.dart|视频识别|视频、随机欢迎语和三类关联分布在多个区段，未展示完整原始配置|features/agents/agent_workspace_page_test.dart|src/pages/roles/editor.tsx:134-158|
|roles7|pages/roles/index|导入角色配置|agents/role_import.dart|RoleImport|系统JSON文件选择、256KiB与凭据字段校验、预览。非微信聊天文件|features/devices/parity_test.dart|src/pages/roles/index.tsx:261-329|
|roles8|pages/roles/index|知识库|agents/knowledge_page.dart|_KnowledgeIndexDialog|名称描述和文档关联分步管理，保留上传重试，无直接多行ID输入|features/agents/ai_resource_pages_test.dart|src/pages/roles/resource-editor.tsx:1-116|
|roles9|pages/roles/index|MCP 工具|agents/mcp_tools_page.dart|_McpEditorDialog|传输、认证、启用和校验，令牌不回填。运行时开关与服务部署待核|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:117-169|
|roles10|pages/roles/index|设备插件|agents/plugin_editor.dart|PluginEditor|插件增改删、输入和返回参数及格式校验。创建有请求测试，编辑删除待联调|features/agents/role_map_test.dart|src/pages/roles/resource-editor.tsx:35-115|
|roles11|pages/roles/index|插件说明|agents/device_plugins_page.dart|_DevicePluginDetailDialog|详情对话框展示动作和参数，保留未知字段，说明未做折叠|features/agents/ai_resource_pages_test.dart|src/pages/roles/plugin-documentation.tsx:1-64|
|roles12|pages/roles/index|切换 AI 角色|agents/agent_editor_page.dart|切换 AI 角色|保存后确认绑定当前设备，列表返回刷新，非列表内直接切换|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:231-238|
|roles13|pages/roles/index|导出角色配置|agents/agent_workspace_page.dart|导出角色配置|确认范围后请求文件并走系统保存，未验证iOS与Android落盘|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:240-255|
|roles14|pages/roles/index|确认已核对副本|agents/agent_workspace_page.dart|确认已核对副本|创建结果不明需核对。仅进程内标志，未跨重启持久化或自动比名|features/devices/parity_test.dart|src/pages/roles/index.tsx:134-155|
|roles15|pages/roles/index|修改尚未保存|agents/agent_editor_page.dart|放弃未保存修改|返回和宽屏切换保护草稿，导入和插件独立页仍有差异|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:179-189|
|roles16|pages/roles/index|保存角色|agents/agent_editor_page.dart|保存角色|编辑覆盖前确认，保存期锁定绑定及删除，新建另走创建|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:192-225|
|roles17|pages/roles/index|删除角色|agents/agent_editor_page.dart|删除角色|不可恢复提示及重新读取设备绑定，未连接线上角色|features/agents/agent_workspace_page_test.dart|src/pages/roles/index.tsx:331-343|
|roles18|pages/roles/index|从草稿移除关联|agents/role_import.dart|从草稿移除关联|导入冲突确认移除后重新预览，普通关联取消仍是直接切换|features/devices/parity_test.dart|src/pages/roles/index.tsx:305-325|
|roles19|pages/roles/index|切换类型时处理设定|agents/role_types.dart|保留我的设定|选择保留或用新默认值，取消不改草稿，保留路径有测试|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:42-54|
|roles20|pages/roles/index|恢复默认设定|agents/role_types.dart|恢复默认设定|已选类型可确认恢复，按目录修订号更新，旧角色不自动推测类型|features/agents/role_map_test.dart|src/pages/roles/editor.tsx:55-62|
|roles21|pages/roles/index|管理工具|agents/mcp_tools_page.dart|_openTool|自建工具进入编辑后可删除，无独立微信操作菜单|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:117-123|
|roles22|pages/roles/index|公共工具详情|agents/mcp_tools_page.dart|_McpDetailDialog|公共工具只读，来源不明不开放写操作|features/agents/ai_resource_pages_test.dart|src/pages/roles/resources.tsx:35-44|
|roles23|pages/roles/index|删除资源|agents/knowledge_page.dart|_deleteIndex|知识库、MCP与插件各自确认删除，引用冲突和实际配额待联调|features/agents/ai_resource_controllers_test.dart|src/pages/roles/resources.tsx:89-99|
