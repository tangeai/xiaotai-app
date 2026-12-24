# ThingConnect Flutter M1-B 设备模块实施记录

> 实施日期：2026-08-20
>
> 对应范围：[架构设计与开发需求清单 18.3 M1-B](../../thingconnect-flutter-architecture-and-checklist.md#183-m1-b-设备模块)

## 1. 实施结论

M1-B 设备模块代码已完成。App 已接入设备配额、列表、命名、验证码绑定、设备 ID 绑定、重置和 RTC Token 全部用户侧接口，并实现与 Web `/devices`、`/bind` 一致的核心流程和视觉语言。

设备列表能够区分首次加载、空数据、失败和正常数据。下拉刷新及手动刷新会保留旧列表，刷新失败提供明确提示和重试入口，不会把接口失败误显示为空设备。

## 2. 接口实现

| 方法 | 路径 | App 行为 |
|---|---|---|
| GET | `/v1/user/quota` | 点击添加设备时检查剩余配额，额度不足阻止进入绑定页 |
| GET | `/v1/user/device/list` | 加载设备列表、在线状态、媒体能力、MAC 和绑定时间 |
| PUT | `/v1/user/device/name` | 保存最多 13 个 Unicode 码点的设备名称并刷新列表 |
| POST | `/v1/user/device/bind` | 提交 6 位数字验证码并展示绑定结果 |
| POST | `/v1/user/device/bind-by-id` | 提交规范化的大写设备 ID 并展示绑定结果 |
| DELETE | `/v1/user/device/reset` | 二次确认后解绑设备，并刷新列表与配额 |
| GET | `/v1/user/device/rtc-token` | 完整解析 Token、App ID、Endpoint 和占线状态，供 M1-C 使用 |

业务错误码 `4001/4002/4003/4004/4040/5001/6002/6003/6004/6011/6013/6015/40300` 已转换为可执行的中文提示。

## 3. DEV 完成映射

| ID | 状态 | 实施结果 |
|---|---|---|
| DEV-001 | 完成 | DeviceSummary 保留全部媒体字段；DeviceQuota、RtcToken 和绑定结果模型已实现 |
| DEV-002 | 完成 | DeviceRepository 七类用户侧设备接口全部接通 |
| DEV-003 | 完成 | 列表 loading、empty、error、data 四态和 Web 风格页面已实现 |
| DEV-004 | 完成 | 数量展示、手动刷新和下拉刷新已实现，刷新失败保留旧数据 |
| DEV-005 | 完成 | 添加设备前实时检查 quota，额度不足明确拦截 |
| DEV-006 | 完成 | 验证码仅允许 6 位数字，主要业务错误有明确结果页 |
| DEV-007 | 完成 | 设备 ID 自动大写并进行基础格式校验，失败可重新输入 |
| DEV-008 | 完成 | 命名弹窗包含设备 ID、实时字数和 13 字符服务端一致校验 |
| DEV-009 | 完成 | 重置二次确认、请求防重复、成功后列表和配额同步刷新 |
| DEV-010 | 完成 | 在线、摄像头、带屏、MAC、绑定时间均在卡片展示 |
| DEV-011 | 完成 | Repository、Controller、路由 Widget 主流程测试已补齐 |

## 4. 验证结果

| 验证项 | 结果 |
|---|---|
| `dart format` | 通过 |
| `flutter analyze` | 无问题 |
| `flutter test` | 35 项通过 |
| Android Debug | 生成 `build/app/outputs/flutter-apk/app-debug.apk` |

自动化测试使用 Mock Repository，不会消耗真实设备配额或重置线上设备。真实验证码绑定、设备在线状态和重置清理仍需使用测试设备完成一次端到端联调。

## 5. 边界

设备卡片中的“实时”“智能体”“联系人”入口保留并提供阶段提示，分别由 M1-C、M2-A、M2-B 实现。本阶段已提前完成 RTC Token 模型和 Repository 接口，M1-C 可直接复用。
