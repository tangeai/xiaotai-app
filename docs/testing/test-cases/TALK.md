# TALK 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-TALK-001

**持续对讲** · `REQ-TALK-01` · L0 / L1 · 已自动化

- **前置**　模拟授权和在线会话
- **步骤**　单击确认，再点主控或顶部停止，另在授权等待时取消、模拟 inactive、切后台和模拟释放失败。分别注入同步 6110、已知无设备或零声道、未知路由和有效输入
- **预期**　持续态显示停止，取消无迟到启动，后台请求停麦，释放失败锁定。已知无效输入提前拦截，未知路由交给 SDK。同步 6110 清意图、请求停止、提示检查权限或输入设备，允许手动重试
- 三端红线见[统一标准](../README.md#ui)。持续态顶部显示「对讲中 · 停止」，短提示不遮控件，锁定红条吸顶。
- **脚本路径**　[live_controller_test.dart](../../../test/features/live/live_controller_test.dart)<br>[live_page_test.dart](../../../test/features/live/live_page_test.dart)<br>[talkback_input_test.dart](../../../test/core/rtc/talkback_input_test.dart)

### TC-APP-TALK-002

**系统麦克风** · `REQ-TALK-01` · L0 / L2 · 仅 L2 手工

- **前置**　隔离移动系统、回环测试音源
- **步骤**　首次请求拒绝后授权，单击持续再停止，切后台
- **预期**　权限提示可恢复，系统录音指示停止，后台无音频上行
- 三端红线见[统一标准](../README.md#ui)。持续态顶部显示「对讲中 · 停止」，短提示不遮控件，锁定红条吸顶。
- **脚本路径**　无，系统专项

### TC-APP-TALK-003

**启动方法抛错后的清理（部分路径）** · `REQ-TALK-02` · L0 / L1 · 已自动化

- **前置**　假会话先置 talking 再抛带码中文异常
- **步骤**　点击确认，等待 10 秒，再手动开启并关闭
- **预期**　显示中文重试提示，停止一次、清胶囊和意图，无自动再开，手动可恢复。仅验证已置 talking 后抛出预制中文异常的路径，未验证异步失败及原生文案转换
- 三端红线见[统一标准](../README.md#ui)。持续态顶部显示「对讲中 · 停止」，短提示不遮控件，锁定红条吸顶。
- **脚本路径**　[live_page_test.dart](../../../test/features/live/live_page_test.dart)

### TC-APP-TALK-004

**无输入通道** · `REQ-TALK-02` · L2 · 仅 L2 手工

- **前置**　隔离系统可禁用音频输入
- **步骤**　禁用输入后开启，恢复输入再手动重试
- **预期**　底层异常映射可操作中文，未循环抢麦
- 三端红线见[统一标准](../README.md#ui)。持续态顶部显示「对讲中 · 停止」，短提示不遮控件，锁定红条吸顶。
- **脚本路径**　无，系统专项

### TC-APP-TALK-005

**提交成功后、运行前异步失败** · `REQ-TALK-02` · L0 / L1 · 已自动化

- **前置**　模拟 connected，授权通过，启动提交成功（等效返回 0），从未收到 running。
- **步骤**　分别注入输入 failed、带英文消息的 onError、failed 后 onError。等待事件队列排空，检查意图、停止调用与提示。另模拟停麦失败或超时，检查锁定。重放旧轮次、旧会话和逆序回调，检查新一轮不受影响。停麦成功时等待 10 秒再单击重试。
- **预期**　失败即清意图，停止一次，提示可操作中文，无自动重开。停麦失败锁定并阻止再次启动，停麦成功时允许一次手动点击重试。
- 三端红线见[统一标准](../README.md#ui)。停止胶囊消失，异常锁定时吸顶告警。
- **脚本路径**　[live_controller_test.dart](../../../test/features/live/live_controller_test.dart)<br>[live_page_test.dart](../../../test/features/live/live_page_test.dart)<br>[talkback_input_test.dart](../../../test/core/rtc/talkback_input_test.dart)
