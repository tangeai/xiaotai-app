# ThingConnect Flutter M2-B 联系人模块实施记录

> 实施日期：2026-08-21
>
> 对应范围：[架构设计与开发需求清单 18.6 M2-B](../../thingconnect-flutter-architecture-and-checklist.md#186-m2-b-联系人)

## 1. 实施结论

M2-B 联系人模块代码已完成。设备卡片“联系人”入口已接入联系人管理页，支持本人设备切换、联系人列表、全账号待审批、添加联系人、同意/拒绝、修改或清空备注、删除 manual 联系人以及手动刷新。

页面延续 Web 端的白色卡片、青绿色主色和清晰分区，并针对移动端使用惰性 Sliver 列表。联系人和待审批分别维护 loading、empty、error、data 状态；待审批失败不会隐藏已成功加载的联系人。App 不直连 MQTT，也不增加轮询或本地数据库。

## 2. 接口实现

| 方法 | 路径 | App 行为 |
|---|---|---|
| GET | `/v1/call/user/contacts?device_id=...` | 加载所选设备的 device、auto、manual 和 VoIP 联系人 |
| GET | `/v1/call/user/contacts/pending` | 独立加载当前账号全部待审批申请 |
| POST | `/v1/call/user/contacts/request` | 禁止添加自己；区分同账号 accepted 和跨账号 pending |
| POST | `/v1/call/user/contacts/respond` | 同意或拒绝后刷新联系人和待审批 |
| PUT | `/v1/call/user/contacts/remark` | 使用 `device_id + peer_id` 更新备注，最多 64 个 Unicode 字符，空值可清除 |
| DELETE | `/v1/call/user/contacts/:id` | 仅允许删除 manual 联系人，删除前二次确认 |

call-server 即使 HTTP 200 仍可能返回业务失败；现有 ApiClient 会按响应 `code` 抛出 AppFailure。`40205/40206/40207/40209/40211/40300/40400` 已转换为可执行的中文提示。

## 3. CON 完成映射

| ID | 状态 | 实施结果 |
|---|---|---|
| CON-001 | 完成 | Contact、PendingContact、请求结果模型完整解析可选字段，并集中定义三类操作权限 |
| CON-002 | 完成 | contacts、pending、request、respond、remark、delete 六类接口全部接通 |
| CON-003 | 完成 | 设备卡片携带 deviceId 进入页面并默认选中，支持切换本人设备 |
| CON-004 | 完成 | 待审批独立加载、失败和重试，不覆盖联系人分区 |
| CON-005 | 完成 | 本地禁止添加自己，accepted/pending 提示不同，成功后双分区刷新 |
| CON-006 | 完成 | 同意、拒绝均防重复提交，成功后刷新 pending 和 contacts |
| CON-007 | 完成 | 备注弹窗提供实时字数，64 字符校验与空值清除已实现 |
| CON-008 | 完成 | manual 显示二次确认删除；auto/voip 不显示删除入口，Repository 再次保护 |
| CON-009 | 完成 | HTTP 200 业务错误由 ApiClient 解析，主要联系人错误码可区分 |
| CON-010 | 完成 | AppBar 刷新和下拉刷新已实现，无 MQTT 直连和轮询 |
| CON-011 | 完成 | Repository、Controller、三类权限页面和设备卡片路由测试已补齐 |

## 4. 验证结果

| 验证项 | 结果 |
|---|---|
| `dart format` | 通过 |
| `flutter analyze` | 无问题 |
| `flutter test` | 55 项通过，其中联系人新增 10 项 |
| Android Debug | 生成 `build/app/outputs/flutter-apk/app-debug.apk` |
| iOS Debug device no-codesign | 生成 `build/ios/iphoneos/Runner.app` |
| Android 模拟器真实读取 | 成功加载 3 台本人设备、0 条待审批和所选设备 2 条 auto 联系人 |
| Android 模拟器设备切换 | 从 `TIRM88GFQUPR` 切换到 `TIRQ88RQXVWG` 后联系人按目标设备正确重载 |
| 权限展示 | 真实 auto 联系人仅显示“改备注”，未出现删除入口 |

真实环境验证只执行了只读请求和设备切换，没有发起申请、审批、修改备注或删除线上数据。写操作的请求结构、刷新行为、权限保护和业务错误由自动化测试覆盖；跨账号完整闭环仍需准备两个测试账号后执行一次联调。

## 5. 边界

- VoIP 授权的移除仍由微信端处理，App 只允许修改备注。
- 首期不接入联系人 MQTT、推送或定时轮询，用户通过下拉或右上角按钮刷新。
- 联系人以服务端为准，不引入本地数据库或离线写入队列。
