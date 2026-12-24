# ThingConnect Flutter M1-A 账号模块实施记录

> 实施日期：2026-08-20
>
> 对应范围：[架构设计与开发需求清单 18.2 M1-A](../../thingconnect-flutter-architecture-and-checklist.md#182-m1-a-账号模块)

## 1. 实施结论

M1-A 账号代码已完成，登录、注册、注册发码、找回密码发码、密码重置、退出登录和 Session 路由均已接入真实接口。页面不再包含 M0 占位操作。

易盾采用 `webview_flutter`：从同一业务域加载现有 `/login` 页面，复用 Web 端已验证的易盾初始化逻辑，通过受控 JavaScript Channel 仅回传 `captcha_id`、`validate` 和 `user`。`captcha_id` 为空时跳过验证，配置加载失败时不允许登录或发码绕过验证。

## 2. 接口实现

| 方法 | 路径 | App 行为 |
|---|---|---|
| GET | `/v1/config/captcha` | 启动认证页时加载并缓存验证码配置 |
| POST | `/v1/user/login` | 登录成功后清理旧 Session、写入 Token 与 user_id |
| POST | `/v1/user/send-code` | 注册发码成功后启动 60 秒倒计时 |
| POST | `/v1/user/register` | 注册成功后直接建立 Session 并进入设备页 |
| POST | `/v1/user/password-reset/send-code` | 始终使用不泄露账号存在性的统一成功提示 |
| POST | `/v1/user/password-reset` | 成功后清理 Session 并返回登录页 |

网络层会解析非 2xx 响应中的业务 Envelope，因此登录接口 HTTP 401 下的 `4091` 仍能正确显示“邮箱或密码错误”，不会误报为已有 Session 失效。

## 3. AUTH 完成映射

| ID | 状态 | 实施结果 |
|---|---|---|
| AUTH-001 | 完成 | 实现 CaptchaConfig、配置 Provider，空 captcha_id 自动跳过 |
| AUTH-002 | 代码完成、iOS 真机待验 | 实现 Android WebView/iOS WKWebView 共用 Gateway；Android 线上实例与可见验证码 DOM 验证通过 |
| AUTH-003 | 完成 | 登录校验、加载态、错误码、Session 保存与设备页跳转已接通 |
| AUTH-004 | 完成 | 注册发码防重复、60 秒倒计时和页面销毁释放已实现 |
| AUTH-005 | 完成 | 邮箱、6 位验证码、密码长度和两次密码一致性校验已实现 |
| AUTH-006 | 完成 | 找回密码发码、隐私提示、重置和返回登录已实现 |
| AUTH-007 | 完成 | 登录前清理旧 Session，退出和密码重置统一清理安全存储 |
| AUTH-008 | 完成 | Repository、Controller、校验器和 Widget 主流程测试已补齐 |

## 4. 验证结果

| 验证项 | 结果 |
|---|---|
| `dart format` | 通过 |
| `flutter analyze` | 无问题 |
| `flutter test` | 28 项通过 |
| Android 集成冒烟 | 通过 |
| Android Release | 生成 `build/app/outputs/flutter-apk/app-release.apk` |
| Android 线上易盾 | 配置、实例 ready、可见 DOM 与错误兜底验证通过 |
| iOS device build | `flutter build ios --debug --no-codesign` 通过 |
| iOS 模拟器 | TiRTC.framework 不含模拟器链接产物，App 无法启动 |
| iOS 易盾真机 | 待可用 iPhone 补验完整交互与票据回传 |

未在自动化测试中向真实邮箱发码或创建账号；真实邮件到达、验证码消费和登录成功仍应使用专用测试账号完成一次联调验收。

## 5. 下一步

进入 M1-B 设备模块。开始 M1-B 前准备一个测试账号；iOS 真机可用时补充易盾交互验收，不需要修改当前 Gateway 架构。
