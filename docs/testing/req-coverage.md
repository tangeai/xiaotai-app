# APP 需求覆盖与重测

按 REQ Matrix v1.0 的适用端，28/28 项 APP 需求已映射，均有至少一条 L1 断言，仅代表存在覆盖证据。REQ-TALK-02 异步失败已有正式 L1 回归，历史 Major 待原测试独立复核，系统输入仍须 L2。另列 REQ-CALL-03 的 APP 占用提示，与 REQ-LIVE-03 共享证据，合计 29 个追踪编号。微信原生通话、H5 引导、REQ-REMIND-01 和 REQ-ADMIN-01 不计入 APP 分母。Wave 2 仍列待补。

按 [用例库](README.md) 的独立 TC 计，共 59 条，已自动化 35/59，待补齐 16/59，仅 L2 手工 8/59。自动化只指该行所述断言，脚本可复用，不能推算整项需求通过率或代码覆盖率。待补含尚缺的产品能力、跨端契约和人工核验，L1 是其目标层。仅 L2 项均须单独记录，详见 [L0 清单](smoke-checklist.md)。

## 变更必重测速查

任何变更均在 PR 列出 REQ-ID、TC、SHA、结果与未验项，同步维护用例、映射和 L1 断言。每次跑完整 L0、受影响模块全量 L1、必要 L2 并在受控报告留脱敏证据。

| 变更 | 追加范围 |
|---|---|
| 产品需求或交互 | 新旧分支行为、相关导航和 UI，跨端比对 |
| Bug 修复 | 最小复现、防回归断言和相邻模块，确认修前失败修后通过 |
| 接口、协议或权限 | 产品与架构同步，服务端 L0 和契约全量，APP 联动回归含拒绝路径 |
| 构建或发布 | REQ-REL-01 离线全量，双平台打包及同提交证据复核 |

## 追踪表

| 需求 | 用例与断言范围 | 层级 | 自动化路径 | 状态 |
|---|---|---|---|---|
| REQ-AUTH-01 | [TC-APP-AUTH-001](test-cases/AUTH.md#tc-app-auth-001) 登录校验 | L0 / L1 | [widget_test.dart](../../test/widget_test.dart)<br>[responsive_accessibility_test.dart](../../test/app/responsive_accessibility_test.dart)<br>[auth_validators_test.dart](../../test/features/auth/auth_validators_test.dart)<br>[auth_controllers_test.dart](../../test/features/auth/auth_controllers_test.dart) | 已自动化 |
| REQ-AUTH-01 | [TC-APP-AUTH-002](test-cases/AUTH.md#tc-app-auth-002) 存储恢复 | L0 / L1 | [session_controller_test.dart](../../test/features/auth/session_controller_test.dart)<br>[widget_test.dart](../../test/widget_test.dart) | 已自动化 |
| REQ-AUTH-01 | [TC-APP-AUTH-003](test-cases/AUTH.md#tc-app-auth-003) 冷重启 | L0 / L2 | — | 仅 L2 手工 |
| REQ-AUTH-02 | [TC-APP-AUTH-004](test-cases/AUTH.md#tc-app-auth-004) 注册与找回 | L1 | [widget_test.dart](../../test/widget_test.dart)<br>[auth_controllers_test.dart](../../test/features/auth/auth_controllers_test.dart)<br>[auth_repository_test.dart](../../test/features/auth/auth_repository_test.dart) | 已自动化 |
| REQ-AUTH-02 | [TC-APP-AUTH-005](test-cases/AUTH.md#tc-app-auth-005) 易盾回调 | L1 | [captcha_gateway_test.dart](../../test/features/auth/captcha_gateway_test.dart)<br>[captcha_bridge.test.cjs](../../test/features/auth/captcha_bridge.test.cjs) | 已自动化 |
| REQ-AUTH-02 | [TC-APP-AUTH-006](test-cases/AUTH.md#tc-app-auth-006) 验证窗口 | L2 | — | 仅 L2 手工 |
| REQ-AUTH-03 | [TC-APP-AUTH-007](test-cases/AUTH.md#tc-app-auth-007) 退出与失效 | L0 / L1 | [widget_test.dart](../../test/widget_test.dart)<br>[session_controller_test.dart](../../test/features/auth/session_controller_test.dart)<br>[app_confirm_dialog_test.dart](../../test/core/ui/app_confirm_dialog_test.dart) | 已自动化 |
| REQ-AUTH-04 | [TC-APP-AUTH-008](test-cases/AUTH.md#tc-app-auth-008) 条款回退 | L1 | [widget_test.dart](../../test/widget_test.dart) | 已自动化 |
| REQ-AUTH-04 | [TC-APP-AUTH-009](test-cases/AUTH.md#tc-app-auth-009) 语言切换 | L1 | — | 待补齐 |
| REQ-DEV-01 | [TC-APP-DEV-001](test-cases/DEV.md#tc-app-dev-001) 列表与刷新 | L0 / L1 | [shared_directory_test.dart](../../test/features/devices/shared_directory_test.dart)<br>[device_card_test.dart](../../test/features/devices/device_card_test.dart)<br>[device_controllers_test.dart](../../test/features/devices/device_controllers_test.dart)<br>[widget_test.dart](../../test/widget_test.dart) | 已自动化 |
| REQ-DEV-01 | [TC-APP-DEV-002](test-cases/DEV.md#tc-app-dev-002) 身份与在线色 | L0 / L1 | — | 待补齐 |
| REQ-DEV-02 | [TC-APP-DEV-003](test-cases/DEV.md#tc-app-dev-003) 绑定与额度 | L0 / L1 | [widget_test.dart](../../test/widget_test.dart)<br>[device_controllers_test.dart](../../test/features/devices/device_controllers_test.dart)<br>[device_id_scanner_page_test.dart](../../test/features/devices/device_id_scanner_page_test.dart)<br>[device_repository_test.dart](../../test/features/devices/device_repository_test.dart) | 已自动化 |
| REQ-DEV-02 | [TC-APP-DEV-004](test-cases/DEV.md#tc-app-dev-004) 相机授权 | L2 | — | 仅 L2 手工 |
| REQ-DEV-03 | [TC-APP-DEV-005](test-cases/DEV.md#tc-app-dev-005) 分享生命周期 | L0 / L1 | [map_views_test.dart](../../test/features/devices/map_views_test.dart)<br>[device_services_test.dart](../../test/features/devices/device_services_test.dart)<br>[widget_test.dart](../../test/widget_test.dart) | 已自动化 |
| REQ-DEV-03 | [TC-APP-DEV-006](test-cases/DEV.md#tc-app-dev-006) 一次领取 | L0 / L1 | — | 待补齐 |
| REQ-DEV-04 | [TC-APP-DEV-007](test-cases/DEV.md#tc-app-dev-007) 访客隔离 | L0 / L1 | [device_card_test.dart](../../test/features/devices/device_card_test.dart)<br>[shared_directory_test.dart](../../test/features/devices/shared_directory_test.dart) | 已自动化 |
| REQ-DEV-04 | [TC-APP-DEV-008](test-cases/DEV.md#tc-app-dev-008) 拒绝越权 | L0 / L1 | — | 待补齐 |
| REQ-DEV-05 | [TC-APP-DEV-009](test-cases/DEV.md#tc-app-dev-009) 名称与解绑 | L0 / L1 | [widget_test.dart](../../test/widget_test.dart)<br>[app_confirm_dialog_test.dart](../../test/core/ui/app_confirm_dialog_test.dart)<br>[device_controllers_test.dart](../../test/features/devices/device_controllers_test.dart) | 已自动化 |
| REQ-DEV-05 | [TC-APP-DEV-010](test-cases/DEV.md#tc-app-dev-010) 设备能力 | L1 | — | 待补齐 |
| REQ-LIVE-01 | [TC-APP-LIVE-001](test-cases/LIVE.md#tc-app-live-001) 观看与全屏 | L0 / L1 | [live_page_test.dart](../../test/features/live/live_page_test.dart) | 已自动化 |
| REQ-LIVE-01 | [TC-APP-LIVE-002](test-cases/LIVE.md#tc-app-live-002) 原生播放 | L0 / L2 | — | 仅 L2 手工 |
| REQ-LIVE-02 | [TC-APP-LIVE-003](test-cases/LIVE.md#tc-app-live-003) 分层与重连 | L0 / L1 | [live_page_test.dart](../../test/features/live/live_page_test.dart)<br>[live_controller_test.dart](../../test/features/live/live_controller_test.dart) | 已自动化 |
| REQ-LIVE-02 | [TC-APP-LIVE-004](test-cases/LIVE.md#tc-app-live-004) 网络切换 | L2 | — | 仅 L2 手工 |
| REQ-LIVE-03 | [TC-APP-LIVE-005](test-cases/LIVE.md#tc-app-live-005) 通话占用与诊断 | L1 | [live_page_test.dart](../../test/features/live/live_page_test.dart) | 已自动化 |
| REQ-TALK-01 | [TC-APP-TALK-001](test-cases/TALK.md#tc-app-talk-001) 持续对讲、同步 6110 与输入探测 | L0 / L1 | [live_controller_test.dart](../../test/features/live/live_controller_test.dart)<br>[live_page_test.dart](../../test/features/live/live_page_test.dart)<br>[talkback_input_test.dart](../../test/core/rtc/talkback_input_test.dart) | 已自动化 |
| REQ-TALK-01 | [TC-APP-TALK-002](test-cases/TALK.md#tc-app-talk-002) 系统麦克风 | L0 / L2 | — | 仅 L2 手工 |
| REQ-TALK-02 | [TC-APP-TALK-003](test-cases/TALK.md#tc-app-talk-003) 启动方法抛错清理（部分路径） | L0 / L1 | [live_page_test.dart](../../test/features/live/live_page_test.dart) | 已自动化 |
| REQ-TALK-02 | [TC-APP-TALK-004](test-cases/TALK.md#tc-app-talk-004) 无输入通道 | L2 | — | 仅 L2 手工 |
| REQ-TALK-02 | [TC-APP-TALK-005](test-cases/TALK.md#tc-app-talk-005) 提交成功后、运行前异步失败 | L0 / L1 | [live_controller_test.dart](../../test/features/live/live_controller_test.dart)<br>[live_page_test.dart](../../test/features/live/live_page_test.dart)<br>[talkback_input_test.dart](../../test/core/rtc/talkback_input_test.dart) | 已自动化 |
| REQ-CTRL-01 | [TC-APP-CTRL-001](test-cases/CTRL.md#tc-app-ctrl-001) 长按、双键松开与取消、回执 | L0 / L1 | [wheel_test.dart](../../test/features/live/wheel_test.dart)<br>[live_controller_test.dart](../../test/features/live/live_controller_test.dart) | 已自动化 |
| REQ-CTRL-01 | [TC-APP-CTRL-002](test-cases/CTRL.md#tc-app-ctrl-002) 执行端停控 | L0 / L2 | — | 仅 L2 手工 |
| REQ-CTRL-02 | [TC-APP-CTRL-003](test-cases/CTRL.md#tc-app-ctrl-003) 滑切和多指 | L0 / L1 | [wheel_test.dart](../../test/features/live/wheel_test.dart) | 已自动化 |
| REQ-CTRL-03 | [TC-APP-CTRL-004](test-cases/CTRL.md#tc-app-ctrl-004) 续期失败 | L0 / L1 | [live_controller_test.dart](../../test/features/live/live_controller_test.dart) | 已自动化 |
| REQ-CTRL-04 | [TC-APP-CTRL-005](test-cases/CTRL.md#tc-app-ctrl-005) 控件与取消 | L1 | [wheel_test.dart](../../test/features/live/wheel_test.dart)<br>[parity_test.dart](../../test/features/devices/parity_test.dart) | 已自动化 |
| REQ-CTRL-04 | [TC-APP-CTRL-006](test-cases/CTRL.md#tc-app-ctrl-006) 编辑保存 | L1 | — | 待补齐 |
| REQ-CALL-01 | [TC-APP-CALL-001](test-cases/CALL.md#tc-app-call-001) 联系人管理 | L0 / L1 | [contact_page_test.dart](../../test/features/contacts/contact_page_test.dart)<br>[contact_controller_test.dart](../../test/features/contacts/contact_controller_test.dart)<br>[activity_palette_test.dart](../../test/features/devices/activity_palette_test.dart) | 已自动化 |
| REQ-CALL-01 | [TC-APP-CALL-002](test-cases/CALL.md#tc-app-call-002) 访客只读 | L0 / L1 | — | 待补齐 |
| REQ-CALL-02 | [TC-APP-CALL-003](test-cases/CALL.md#tc-app-call-003) 设备房间 | L1 | [group_talk_page_test.dart](../../test/features/group_talk/group_talk_page_test.dart)<br>[group_talk_repository_test.dart](../../test/features/group_talk/group_talk_repository_test.dart)<br>[group_talk_controller_test.dart](../../test/features/group_talk/group_talk_controller_test.dart) | 已自动化 |
| REQ-CALL-02 | [TC-APP-CALL-004](test-cases/CALL.md#tc-app-call-004) 限流与超时 | L1 | — | 待补齐 |
| REQ-CALL-03 | [TC-APP-CALL-005](test-cases/CALL.md#tc-app-call-005) 仅占用提示 | L1 | [live_page_test.dart](../../test/features/live/live_page_test.dart) | 已自动化 |
| REQ-AI-01 | [TC-APP-AI-001](test-cases/AI.md#tc-app-ai-001) 角色与试听 | L1 | [agent_workspace_page_test.dart](../../test/features/agents/agent_workspace_page_test.dart)<br>[agent_models_test.dart](../../test/features/agents/agent_models_test.dart)<br>[agent_controllers_test.dart](../../test/features/agents/agent_controllers_test.dart)<br>[widget_test.dart](../../test/widget_test.dart) | 已自动化 |
| REQ-AI-01 | [TC-APP-AI-002](test-cases/AI.md#tc-app-ai-002) 导入校验 | L1 | [parity_test.dart](../../test/features/devices/parity_test.dart) | 已自动化 |
| REQ-AI-01 | [TC-APP-AI-003](test-cases/AI.md#tc-app-ai-003) 导出回读 | L1 | — | 待补齐 |
| REQ-AI-02 | [TC-APP-AI-004](test-cases/AI.md#tc-app-ai-004) 资源管理 | L1 | [ai_resource_pages_test.dart](../../test/features/agents/ai_resource_pages_test.dart)<br>[ai_resource_controllers_test.dart](../../test/features/agents/ai_resource_controllers_test.dart)<br>[ai_resource_models_test.dart](../../test/features/agents/ai_resource_models_test.dart) | 已自动化 |
| REQ-AI-02 | [TC-APP-AI-005](test-cases/AI.md#tc-app-ai-005) 跨端写入合同 | L1 | — | 待补齐 |
| REQ-AI-03 | [TC-APP-AI-006](test-cases/AI.md#tc-app-ai-006) 对话记录 | L0 / L1 | [map_views_test.dart](../../test/features/devices/map_views_test.dart)<br>[device_services_test.dart](../../test/features/devices/device_services_test.dart)<br>[activity_palette_test.dart](../../test/features/devices/activity_palette_test.dart) | 已自动化 |
| REQ-AI-03 | [TC-APP-AI-007](test-cases/AI.md#tc-app-ai-007) 确认删除 | L1 | — | 待补齐 |
| REQ-REC-01 | [TC-APP-REC-001](test-cases/REC.md#tc-app-rec-001) 识别配置 | L1 | [device_services_test.dart](../../test/features/devices/device_services_test.dart)<br>[map_views_test.dart](../../test/features/devices/map_views_test.dart) | 已自动化 |
| REQ-REC-01 | [TC-APP-REC-002](test-cases/REC.md#tc-app-rec-002) 访客方案 | L1 | — | 待补齐 |
| REQ-REC-02 | [TC-APP-REC-003](test-cases/REC.md#tc-app-rec-003) 识别列表详情 | L0 / L1 | [activity_palette_test.dart](../../test/features/devices/activity_palette_test.dart)<br>[map_views_test.dart](../../test/features/devices/map_views_test.dart)<br>[device_services_test.dart](../../test/features/devices/device_services_test.dart)<br>[parity_test.dart](../../test/features/devices/parity_test.dart)<br>[gallery_test.dart](../../test/features/devices/gallery_test.dart) | 已自动化 |
| REQ-REC-02 | [TC-APP-REC-004](test-cases/REC.md#tc-app-rec-004) 导出内容 | L1 | — | 待补齐 |
| REQ-ME-01 | [TC-APP-ME-001](test-cases/ME.md#tc-app-me-001) 个人中心 | L0 / L1 | [widget_test.dart](../../test/widget_test.dart) | 已自动化 |
| REQ-ME-01 | [TC-APP-ME-002](test-cases/ME.md#tc-app-me-002) 其他入口 | L0 / L1 | — | 待补齐 |
| REQ-UI-01 | [TC-APP-UI-001](test-cases/UI.md#tc-app-ui-001) 窄屏与弹窗 | L0 / L1 | [responsive_accessibility_test.dart](../../test/app/responsive_accessibility_test.dart)<br>[widget_test.dart](../../test/widget_test.dart)<br>[live_page_test.dart](../../test/features/live/live_page_test.dart)<br>[activity_palette_test.dart](../../test/features/devices/activity_palette_test.dart)<br>[app_confirm_dialog_test.dart](../../test/core/ui/app_confirm_dialog_test.dart) | 已自动化 |
| REQ-UI-01 | [TC-APP-UI-002](test-cases/UI.md#tc-app-ui-002) 全站巡检 | L0 / L1 | — | 待补齐 |
| REQ-REL-01 | [TC-APP-REL-001](test-cases/REL.md#tc-app-rel-001) 包与名称 | L0 / L1 | [release_check_test.dart](../../test/tool/release_check_test.dart)<br>[test_app_names.py](../../.github/test_app_names.py)<br>[test_pgyer.py](../../.github/test_pgyer.py)<br>[release_check.dart](../../tool/release_check.dart) | 已自动化 |
| REQ-REL-01 | [TC-APP-REL-002](test-cases/REL.md#tc-app-rel-002) 来源与权限、唯一精确输出 | L0 / L1 | [test_pgyer.py](../../.github/test_pgyer.py) | 已自动化 |
| REQ-REL-01 | [TC-APP-REL-003](test-cases/REL.md#tc-app-rel-003) 正式发布核验、独立成功门禁 | L0 / L1 | [test_release.py](../../.github/test_release.py) | 已自动化 |
| REQ-REL-01 | [TC-APP-REL-004](test-cases/REL.md#tc-app-rel-004) 提审证据 | L0 / L1 | — | 待补齐 |
