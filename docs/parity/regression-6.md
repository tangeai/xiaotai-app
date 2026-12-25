# 1.0.0+6 回归范围

按[功能地图](views.md)逐项列出 18 条路由、77 个状态。iPhone 17（iOS 27.3）沿用已登录的原安装，12 项仅核实表中所列交互。登录和画面恢复由使用者此前确认。现场通过辅助功能操作，未读取视频帧，未验证像素、声音或记录内容。未开麦、下发指令、提交表单、退出账号或修改远端数据。

本次独立构建未覆盖安装。Flutter 全量 324 项通过，离线列对应地图所列的相关测试文件，仅证明相关用例执行通过。写操作、权限弹窗、异常和时序使用假服务或合成输入。待验项包含未操作的分支、真机、真实服务及 Android。微信功能缺前置的状态不能据此验收。

|状态|功能|iOS 模拟器实际操作|离线回归（test/）|待验|
|---|---|---|---|---|
|login0|登录 / 注册|未操作|widget_test.dart|现场流程及双端真机|
|login1|人机验证|未操作|features/auth/captcha_gateway_test.dart|微信环境或外部验证|
|register0|验证账号|未操作|widget_test.dart|现场流程及双端真机|
|register1|验证码与设置密码|未操作|widget_test.dart|现场流程及双端真机|
|register2|设置密码|未操作|widget_test.dart|现场流程及双端真机|
|forgot-password0|找回密码|未操作|widget_test.dart|现场流程及双端真机|
|legal0|协议正文|协议正文与返回|widget_test.dart|其余分支及双端真机|
|devices0|我的设备|滚动列表、切换我的、返回|widget_test.dart|其余分支及双端真机|
|devices1|更多操作|打开更多菜单|features/devices/device_card_test.dart|其余分支及双端真机|
|devices2|设置或修改设备名称|未操作|widget_test.dart|现场流程及双端真机|
|devices3|设备信息|打开信息并关闭|widget_test.dart|其余分支及双端真机|
|devices4|授权与通话|未操作|features/devices/device_card_test.dart|微信环境或外部验证|
|devices5|解绑与退出|未操作|widget_test.dart|现场流程及双端真机|
|devices6|名称已保存|未操作|widget_test.dart|现场流程及双端真机|
|devices7|退出分享|未操作|widget_test.dart|现场流程及双端真机|
|devices8|放弃修改|未操作|widget_test.dart|现场流程及双端真机|
|bind0|绑定码|未操作|widget_test.dart|现场流程及双端真机|
|bind1|设备 ID|未操作|features/devices/device_id_scanner_page_test.dart|现场流程及双端真机|
|device-sharing0|生成一次性二维码|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|device-sharing1|管理分享|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|device-sharing2|撤销访问|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|device-sharing3|取消邀请|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|device-share0|领取中与失效|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|account0|我的账号|我的页面与只读入口|widget_test.dart|其余分支及双端真机|
|account1|退出登录|未操作|widget_test.dart|现场流程及双端真机|
|contacts0|联系人|进入联系人并返回|features/contacts/contact_page_test.dart|其余分支及双端真机|
|contacts1|添加联系人|未操作|features/contacts/contact_page_test.dart|现场流程及双端真机|
|contacts2|备注与删除|未操作|features/contacts/contact_page_test.dart|现场流程及双端真机|
|contacts3|删除联系人|未操作|features/contacts/contact_page_test.dart|现场流程及双端真机|
|room0|创建或加入|看到创建和加入入口后返回|features/group_talk/group_talk_page_test.dart|其余分支及双端真机|
|room1|当前房间|未操作|features/group_talk/group_talk_controller_test.dart|现场流程及双端真机|
|room2|加入房间|未操作|features/group_talk/group_talk_page_test.dart|现场流程及双端真机|
|room3|退出房间|未操作|features/group_talk/group_talk_page_test.dart|现场流程及双端真机|
|history0|会话列表|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|history1|单条会话|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|history2|删除会话|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|playback0|微信容器|未操作|features/live/live_page_test.dart|微信环境或外部验证|
|playback1|内嵌播放器|在线设备短时预览，收起、展开控制，再返回|features/live/live_page_test.dart|其余分支及双端真机|
|playback2|会话失效|未操作|widget_test.dart|现场流程及双端真机|
|playback3|控制配置|未操作|features/live/wheel_test.dart|现场流程及双端真机|
|playback4|确认硬件动作|未操作|features/live/wheel_test.dart|现场流程及双端真机|
|playback5|恢复设备默认|未操作|features/live/wheel_test.dart|现场流程及双端真机|
|recognition0|识别设置|进入 AI 识别并返回|features/devices/map_views_test.dart|其余分支及双端真机|
|recognition1|声音类型排序|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|recognition2|微信提醒与接收人|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|recognition3|替换接收微信|未操作|features/devices/map_views_test.dart|微信环境或外部验证|
|notifications0|提醒卡|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|recognition-records0|记录列表|从我的进入全部记录并返回|features/devices/map_views_test.dart|其余分支及双端真机|
|recognition-records1|展开筛选|展开及收起筛选|features/devices/map_views_test.dart|其余分支及双端真机|
|recognition-record0|声音检测|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|recognition-record1|会议纪要|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|recognition-record2|逐字稿|未操作|features/devices/map_views_test.dart|现场流程及双端真机|
|recognition-record3|识图详情|未操作|features/devices/gallery_test.dart|现场流程及双端真机|
|roles0|角色库|进入角色库并返回|features/agents/agent_workspace_page_test.dart|其余分支及双端真机|
|roles1|访客角色|未操作|widget_test.dart|现场流程及双端真机|
|roles2|创建副本与导出|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles3|角色编辑|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles4|类型与语音|未操作|features/agents/role_map_test.dart|现场流程及双端真机|
|roles5|模型与记忆|未操作|features/agents/role_map_test.dart|现场流程及双端真机|
|roles6|扩展能力|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles7|导入角色配置|未操作|features/devices/parity_test.dart|现场流程及双端真机|
|roles8|知识库|未操作|features/agents/ai_resource_pages_test.dart|现场流程及双端真机|
|roles9|MCP 工具|未操作|features/agents/ai_resource_pages_test.dart|现场流程及双端真机|
|roles10|设备插件|未操作|features/agents/role_map_test.dart|现场流程及双端真机|
|roles11|插件说明|未操作|features/agents/ai_resource_pages_test.dart|现场流程及双端真机|
|roles12|切换 AI 角色|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles13|导出角色配置|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles14|确认已核对副本|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles15|修改尚未保存|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles16|保存角色|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles17|删除角色|未操作|features/agents/agent_workspace_page_test.dart|现场流程及双端真机|
|roles18|从草稿移除关联|未操作|features/devices/parity_test.dart|现场流程及双端真机|
|roles19|切换类型时处理设定|未操作|features/agents/role_map_test.dart|现场流程及双端真机|
|roles20|恢复默认设定|未操作|features/agents/role_map_test.dart|现场流程及双端真机|
|roles21|管理工具|未操作|features/agents/ai_resource_pages_test.dart|现场流程及双端真机|
|roles22|公共工具详情|未操作|features/agents/ai_resource_pages_test.dart|现场流程及双端真机|
|roles23|删除资源|未操作|features/agents/ai_resource_pages_test.dart|现场流程及双端真机|
