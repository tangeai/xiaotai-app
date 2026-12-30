# DEV 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-DEV-001

**列表与刷新** · `REQ-DEV-01` · L0 / L1 · 已自动化

- **前置**　主人、访客、离线和延迟响应
- **步骤**　加载两类卡片，令主人列表失败再刷新，点离线入口
- **预期**　分享项独立可见，离线提示，旧数据保留，长名无布局异常
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　[shared_directory_test.dart](../../../test/features/devices/shared_directory_test.dart)<br>[device_card_test.dart](../../../test/features/devices/device_card_test.dart)<br>[device_controllers_test.dart](../../../test/features/devices/device_controllers_test.dart)<br>[widget_test.dart](../../../test/widget_test.dart)

### TC-APP-DEV-002

**身份与在线色** · `REQ-DEV-01` · L0 / L1 · 待补齐

- **前置**　在线主人和访客卡片同屏
- **步骤**　逐卡切换在线态，取色并比对角标
- **预期**　身份可辨，在线图标浅绿、边框符合红线
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　暂无，按步骤核验

### TC-APP-DEV-003

**绑定与额度** · `REQ-DEV-02` · L0 / L1 · 已自动化

- **前置**　模拟余量为零再设为一
- **步骤**　点添加，试五位及六位码，切 ID 模式注入扫码结果，模拟离线错误码
- **预期**　零额度拦截，短码不能提交，六位成功，扫码预填，离线错误映射正确
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　[widget_test.dart](../../../test/widget_test.dart)<br>[device_controllers_test.dart](../../../test/features/devices/device_controllers_test.dart)<br>[device_id_scanner_page_test.dart](../../../test/features/devices/device_id_scanner_page_test.dart)<br>[device_repository_test.dart](../../../test/features/devices/device_repository_test.dart)

### TC-APP-DEV-004

**相机授权** · `REQ-DEV-02` · L2 · 仅 L2 手工

- **前置**　隔离移动系统和生成的测试码
- **步骤**　拒绝相机再授权，扫描合成码
- **预期**　拒绝可返回，授权后正确预填不自动写入
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　无，系统专项

### TC-APP-DEV-005

**分享生命周期** · `REQ-DEV-03` · L0 / L1 · 已自动化

- **前置**　模拟邀请、已领取和过期响应
- **步骤**　打开二维码、尝试过期领取，撤销访问、取消邀请和退出分享时点取消，核对领取及删除路径
- **预期**　显示有效期和保存入口，过期无重试，管理取消无删除，退出取消仍见设备，路径分流
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　[map_views_test.dart](../../../test/features/devices/map_views_test.dart)<br>[device_services_test.dart](../../../test/features/devices/device_services_test.dart)<br>[widget_test.dart](../../../test/widget_test.dart)

### TC-APP-DEV-006

**一次领取** · `REQ-DEV-03` · L0 / L1 · 待补齐

- **前置**　隔离服务端夹具和可控时钟
- **步骤**　分别在 15 分钟前、到期时领取不同邀请，重领成功过的邀请并核额度
- **预期**　到期和重复领取失败，首次成功不扣访客额度，导出 PNG 可解码
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　暂无，按步骤核验

### TC-APP-DEV-007

**访客隔离** · `REQ-DEV-04` · L0 / L1 · 已自动化

- **前置**　分享卡片
- **步骤**　展开更多操作，退出分享后注入过期列表响应
- **预期**　无邀请、管理或解绑入口，退出项不被迟到响应恢复
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　[device_card_test.dart](../../../test/features/devices/device_card_test.dart)<br>[shared_directory_test.dart](../../../test/features/devices/shared_directory_test.dart)

### TC-APP-DEV-008

**拒绝越权** · `REQ-DEV-04` · L0 / L1 · 待补齐

- **前置**　服务端联动测试桩
- **步骤**　在隔离契约测试中以访客角色请求管理并向客户端返回 403
- **预期**　服务端拒绝写入，客户端无成功提示，权限收回后不可操作
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　暂无，按步骤核验

### TC-APP-DEV-009

**名称与解绑** · `REQ-DEV-05` · L0 / L1 · 已自动化

- **前置**　主人卡片和模拟仓库
- **步骤**　输入 14、13 个补充平面字符，取消后继续编辑再放弃，打开详情及解绑并取消
- **预期**　超长拒绝，计数按码点，放弃不写，详情可打开，解绑确认红且取消无重置
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　[widget_test.dart](../../../test/widget_test.dart)<br>[app_confirm_dialog_test.dart](../../../test/core/ui/app_confirm_dialog_test.dart)<br>[device_controllers_test.dart](../../../test/features/devices/device_controllers_test.dart)

### TC-APP-DEV-010

**设备能力** · `REQ-DEV-05` · L1 · 待补齐

- **前置**　含软硬件与媒体能力的模拟详情
- **步骤**　展开设备信息，逐项核对值和缺省值
- **预期**　版本和能力准确，缺失不伪报
- 三端红线见[统一标准](../README.md#ui)。在线浅绿、身份角标清晰，13 码点名不碰撞，解绑确认红。
- **脚本路径**　暂无，按步骤核验
