# 双端打包

进入 [Actions → Mobile packages](https://github.com/tangeai/xiaotai-app/actions/workflows/mobile.yml)，选 main，点击 Run workflow。默认只做测试包，勾选 sign 才尝试正式签名。推送 v* 标签自动尝试签名，标签提交须已合入 main，名称须匹配 pubspec.yaml 的版本，例如 1.0.0+1 对应 v1.0.0 或 v1.0.0+1。发版前先递增构建号。

登录 GitHub，在运行详情的 Artifacts 中按版本和平台下载，保留 14 天。两端独立执行。流程不创建 Release，也不上架。公开仓库的产物可被外部用户下载，请勿打入私密数据。

| 平台 | 未请求签名或该端签名材料全空 | 签名齐全 |
| --- | --- | --- |
| Android | debug-test.apk，调试签名，仅供测试 | signed.apk、signed.aab |
| iOS | unsigned-test.app.zip，无签名真机应用，不能直接安装或用于模拟器 | signed.ipa，仅供 App Store Connect 分发 |

## 配置

在 Settings → Environments 预先建立 mobile-signing，限制部署来源为 main 分支和受保护的 v* 标签，配置必需审核人，审核提交及工作流后再批准。用仓库规则限制标签创建与修改。签名 Secrets 仅放在此环境，勿放在仓库级或 mobile-test 环境。二进制文件采用单行 Base64。请勿提交证书或密码。

- Android 需要 ANDROID_KEYSTORE_BASE64（正式 JKS）、ANDROID_STORE_PASSWORD、ANDROID_KEY_ALIAS、ANDROID_KEY_PASSWORD。禁止使用调试证书。
- iOS 需要 IOS_P12_BASE64（含私钥的 Apple Distribution 证书）、IOS_P12_PASSWORD（非空）、IOS_PROFILE_BASE64（同团队、包含该证书且匹配 com.tangeai.thingconnect 的 App Store 描述文件）。从描述文件读取 Team ID。
- 若 TiRTC Maven 需要鉴权，请配置只读的 TIRTC_MAVEN_USERNAME 和 TIRTC_MAVEN_PASSWORD，普通 CI 也使用这两个仓库 Secrets。

请求签名时，某端材料部分缺失或无效会导致该端失败。日志中若出现 CocoaPods 版本冲突，可在 flutter pub get 后进入 ios 执行 pod update TiRTC，与 CI 一致。Android CI 使用 JDK 17。
