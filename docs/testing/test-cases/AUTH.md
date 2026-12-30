# AUTH 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-AUTH-001

**登录校验** · `REQ-AUTH-01` · L0 / L1 · 已自动化

- **前置**　空存储、模拟邮箱和大陆号码
- **步骤**　从注册切到登录，填错密码，再用合法输入先拒绝协议后同意提交
- **预期**　密码规则和凭据错误有提示，未同意时零登录请求，同意后进设备页
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　[widget_test.dart](../../../test/widget_test.dart)<br>[responsive_accessibility_test.dart](../../../test/app/responsive_accessibility_test.dart)<br>[auth_validators_test.dart](../../../test/features/auth/auth_validators_test.dart)<br>[auth_controllers_test.dart](../../../test/features/auth/auth_controllers_test.dart)

### TC-APP-AUTH-002

**存储恢复** · `REQ-AUTH-01` · L0 / L1 · 已自动化

- **前置**　内存会话有值或为空
- **步骤**　初始化会话控制器并打开根页面
- **预期**　有值进设备，空值回登录或首次注册
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　[session_controller_test.dart](../../../test/features/auth/session_controller_test.dart)<br>[widget_test.dart](../../../test/widget_test.dart)

### TC-APP-AUTH-003

**冷重启** · `REQ-AUTH-01` · L0 / L2 · 仅 L2 手工

- **前置**　隔离 iOS 与 Android 测试安装，已有合成登录态
- **步骤**　杀进程后冷启两次，核对会话和系统错误码
- **预期**　无需再登录，iOS 无 Keychain -34018
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　无，系统专项

### TC-APP-AUTH-004

**注册与找回** · `REQ-AUTH-02` · L1 · 已自动化

- **前置**　中文和英文区域、模拟验证服务
- **步骤**　走账号、验证码、密码三步，重复发送、输入过期码，切英文注册并走找回
- **预期**　60s 冷却、错误可重试，英文注册仅邮箱，重置清会话
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　[widget_test.dart](../../../test/widget_test.dart)<br>[auth_controllers_test.dart](../../../test/features/auth/auth_controllers_test.dart)<br>[auth_repository_test.dart](../../../test/features/auth/auth_repository_test.dart)

### TC-APP-AUTH-005

**易盾回调** · `REQ-AUTH-02` · L1 · 已自动化

- **前置**　模拟 SDK 和时钟
- **步骤**　触发静默成功、交互取消、超时后旧回调
- **预期**　成功仅一次，失败留页，旧回调无效
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　[captcha_gateway_test.dart](../../../test/features/auth/captcha_gateway_test.dart)<br>[captcha_bridge.test.cjs](../../../test/features/auth/captcha_bridge.test.cjs)

### TC-APP-AUTH-006

**验证窗口** · `REQ-AUTH-02` · L2 · 仅 L2 手工

- **前置**　隔离系统 WebView 和合成挑战页
- **步骤**　切前后台，取消弹层再打开完成
- **预期**　无白屏、遮挡或重复提交
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　无，系统专项

### TC-APP-AUTH-007

**退出与失效** · `REQ-AUTH-03` · L0 / L1 · 已自动化

- **前置**　已登录、模拟并发未授权
- **步骤**　我的点退出并取消，再确认，另并发触发失效
- **预期**　确认绿，取消保留会话，确认清空回登录，并发失效只清一次
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　[widget_test.dart](../../../test/widget_test.dart)<br>[session_controller_test.dart](../../../test/features/auth/session_controller_test.dart)<br>[app_confirm_dialog_test.dart](../../../test/core/ui/app_confirm_dialog_test.dart)

### TC-APP-AUTH-008

**条款回退** · `REQ-AUTH-04` · L1 · 已自动化

- **前置**　未登录且打包两份本地协议
- **步骤**　依次打开用户协议和隐私政策再返回
- **预期**　两页 Markdown 正文非空且能回登录
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　[widget_test.dart](../../../test/widget_test.dart)

### TC-APP-AUTH-009

**语言切换** · `REQ-AUTH-04` · L1 · 待补齐

- **前置**　Wave 2 中英文资源
- **步骤**　切英文再切中文，比对两端词条和条款版本
- **预期**　选择生效，词条无遗漏，条款同版
- 三端红线见[统一标准](../README.md#ui)。浅色表单、主操作绿，协议可回退，退出确认绿。
- **脚本路径**　暂无，按步骤核验
