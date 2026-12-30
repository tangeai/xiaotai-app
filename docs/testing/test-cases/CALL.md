# CALL 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-CALL-001

**联系人管理** · `REQ-CALL-01` · L0 / L1 · 已自动化

- **前置**　模拟同账号、跨账号及待审批项
- **步骤**　查看自动项，发申请、审批、改备注、删手动项，再切换筛选
- **预期**　同账号标识可见，受保护项禁止删除，写后刷新，筛选选中为浅绿底绿边
- 三端红线见[统一标准](../README.md#ui)。筛选选中 #EBF5EF 底、#B7E1C9 边，退房先确认。
- **脚本路径**　[contact_page_test.dart](../../../test/features/contacts/contact_page_test.dart)<br>[contact_controller_test.dart](../../../test/features/contacts/contact_controller_test.dart)<br>[activity_palette_test.dart](../../../test/features/devices/activity_palette_test.dart)

### TC-APP-CALL-002

**访客只读** · `REQ-CALL-01` · L0 / L1 · 待补齐

- **前置**　访客联系人列表
- **步骤**　切换筛选后检查申请、审批、备注和删除入口
- **预期**　仅可浏览，无写入请求
- 三端红线见[统一标准](../README.md#ui)。筛选选中 #EBF5EF 底、#B7E1C9 边，退房先确认。
- **脚本路径**　暂无，按步骤核验

### TC-APP-CALL-003

**设备房间** · `REQ-CALL-02` · L1 · 已自动化

- **前置**　模拟已验证和未验证快照
- **步骤**　建房、用六位房号和可选四位密码加入，试非法输入，再确认退出
- **预期**　非法值零请求，未核实显示同步中，退房锁定原目标，成功恢复可用操作
- 三端红线见[统一标准](../README.md#ui)。筛选选中 #EBF5EF 底、#B7E1C9 边，退房先确认。
- **脚本路径**　[group_talk_page_test.dart](../../../test/features/group_talk/group_talk_page_test.dart)<br>[group_talk_repository_test.dart](../../../test/features/group_talk/group_talk_repository_test.dart)<br>[group_talk_controller_test.dart](../../../test/features/group_talk/group_talk_controller_test.dart)

### TC-APP-CALL-004

**限流与超时** · `REQ-CALL-02` · L1 · 待补齐

- **前置**　隔离房间服务与可控时钟
- **步骤**　触发限流，清空成员后推进服务端超时并刷新
- **预期**　明确限流，过期房间不能再加入，客户端状态同步
- 三端红线见[统一标准](../README.md#ui)。筛选选中 #EBF5EF 底、#B7E1C9 边，退房先确认。
- **脚本路径**　暂无，按步骤核验

### TC-APP-CALL-005

**仅占用提示** · `REQ-CALL-03` · L1 · 已自动化

- **前置**　模拟微信通话占用
- **步骤**　进入实时页观察提示并等三秒
- **预期**　显示设备正在其他通话中并自动消失，无布局跳动
- 三端红线见[统一标准](../README.md#ui)。筛选选中 #EBF5EF 底、#B7E1C9 边，退房先确认。
- **脚本路径**　[live_page_test.dart](../../../test/features/live/live_page_test.dart)
