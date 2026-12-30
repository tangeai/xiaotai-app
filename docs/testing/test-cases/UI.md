# UI 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-UI-001

**窄屏与弹窗** · `REQ-UI-01` · L0 / L1 · 已自动化

- **前置**　320×568、1.6 倍字和长名称
- **步骤**　打开登录、绑定、实时、筛选和两类确认框，检查焦点、按钮、文字与配色
- **预期**　覆盖页面无布局异常，弹窗水平居中，标题获初焦，按钮等宽高至少 44px，确认文字不超行
- 三端红线见[统一标准](../README.md#ui)。按总表逐色比对，320px、1.6 倍字下无溢出或碰撞。
- **脚本路径**　[responsive_accessibility_test.dart](../../../test/app/responsive_accessibility_test.dart)<br>[widget_test.dart](../../../test/widget_test.dart)<br>[live_page_test.dart](../../../test/features/live/live_page_test.dart)<br>[activity_palette_test.dart](../../../test/features/devices/activity_palette_test.dart)<br>[app_confirm_dialog_test.dart](../../../test/core/ui/app_confirm_dialog_test.dart)

### TC-APP-UI-002

**全站巡检** · `REQ-UI-01` · L0 / L1 · 待补齐

- **前置**　中英文长文、13 码点名和大字号
- **步骤**　遍历页面和关闭叉，量热区与字框，模拟触摸弹窗并比色
- **预期**　所有热区至少 44×44，无碰撞、裁剪、蓝框或色差
- 三端红线见[统一标准](../README.md#ui)。按总表逐色比对，320px、1.6 倍字下无溢出或碰撞。
- **脚本路径**　暂无，按步骤核验
