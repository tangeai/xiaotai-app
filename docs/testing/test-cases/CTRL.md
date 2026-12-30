# CTRL 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-CTRL-001

**长按与回执** · `REQ-CTRL-01` · L0 / L1 · 已自动化

- **前置**　假时钟和模拟按键
- **步骤**　长按方向、回中、K1–K7，各侧键与下一键并按（K7 配 K1），检查 199/200/400ms，分别抬起或取消主键，再等 600ms 后释放另一键并再等 600ms，注入乱序回执
- **预期**　200ms 续期，400ms 各两次，主键立即只停一次，另一键累计五次心跳后也只停一次，无额外心跳，旧 req_id 不影响新代
- 三端红线见[统一标准](../README.md#ui)。不显示 dpad 和重复键名，长标签最多两行省略，确认框双等宽。
- **脚本路径**　[wheel_test.dart](../../../test/features/live/wheel_test.dart)<br>[live_controller_test.dart](../../../test/features/live/live_controller_test.dart)

### TC-APP-CTRL-002

**执行端停控** · `REQ-CTRL-01` · L0 / L2 · 仅 L2 手工

- **前置**　另行批准的隔离安全台架，无负载
- **步骤**　按住方向后松手，观察回执和执行端状态
- **预期**　执行端停止，无迟到动作
- 三端红线见[统一标准](../README.md#ui)。不显示 dpad 和重复键名，长标签最多两行省略，确认框双等宽。
- **脚本路径**　无，系统专项

### TC-APP-CTRL-003

**滑切和多指** · `REQ-CTRL-02` · L0 / L1 · 已自动化

- **前置**　方向盘及两个模拟触点
- **步骤**　单指上滑向右，第二指按下，首指抬起或取消后移动旧指
- **预期**　滑切无中间 stop，主指结束立即停，旧指不接管
- 三端红线见[统一标准](../README.md#ui)。不显示 dpad 和重复键名，长标签最多两行省略，确认框双等宽。
- **脚本路径**　[wheel_test.dart](../../../test/features/live/wheel_test.dart)

### TC-APP-CTRL-004

**续期失败** · `REQ-CTRL-03` · L0 / L1 · 已自动化

- **前置**　模拟积压和迟到失败
- **步骤**　连续发 ping，返回 hold not active，重新按下后重放旧回执
- **预期**　当前续期被拒、显示中文停控提示，积压受限，旧回执不误停新按压
- 三端红线见[统一标准](../README.md#ui)。不显示 dpad 和重复键名，长标签最多两行省略，确认框双等宽。
- **脚本路径**　[live_controller_test.dart](../../../test/features/live/live_controller_test.dart)

### TC-APP-CTRL-005

**控件与取消** · `REQ-CTRL-04` · L1 · 已自动化

- **前置**　可编辑配置和确认型回中键
- **步骤**　打开编辑器，取消恢复默认，点击回中并取消，检查侧键
- **预期**　顶显设备名，无原始 dpad 和重复标签，侧键两行省略，取消不发动作
- 三端红线见[统一标准](../README.md#ui)。不显示 dpad 和重复键名，长标签最多两行省略，确认框双等宽。
- **脚本路径**　[wheel_test.dart](../../../test/features/live/wheel_test.dart)<br>[parity_test.dart](../../../test/features/devices/parity_test.dart)

### TC-APP-CTRL-006

**编辑保存** · `REQ-CTRL-04` · L1 · 待补齐

- **前置**　模拟可写按键配置
- **步骤**　改名和确认开关，保存重开，再确认恢复默认
- **预期**　持久化设置准确，恢复后回默认值
- 三端红线见[统一标准](../README.md#ui)。不显示 dpad 和重复键名，长标签最多两行省略，确认框双等宽。
- **脚本路径**　暂无，按步骤核验
