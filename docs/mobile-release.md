# 双端打包

## 1.0.0+7 蒲公英更新说明

更新小钛图标。自有设备和收到的分享分别加载，加载失败可以单独重试。分享设备支持 AI 会议纪要、AI 识别、AI 识图和异常提醒，需配套服务端更新。提醒间隔各自设置，接收提醒请在微信小程序中授权。

## 1.0.0+6 蒲公英更新说明

实时查看保留独立顶部导航，展开硬件面板时画面等比铺满，收起后恢复完整比例。优化按住对讲时的边缘触控，避免松手或退出后才开始对讲。修复 iOS 登录验证页显示问题。

## 1.0.0+5 蒲公英更新说明

登录、注册和找回密码可直接输入邮箱或手机号。设备绑定支持粘贴六位绑定码。优化设备分享、联系人和多人对讲页面，查找及切换 AI 角色更方便。新增识别记录筛选和会议纪要分段阅读，查看会话后返回可保留列表位置。

## 1.0.0+4 蒲公英更新说明

Android 版使用新包名，需独立安装并重新登录，可与旧版并存。修复重新登录后偶尔被旧请求退出的问题。注册或找回密码时，短时间返回再进入仍可使用已收到的验证码。统一邮箱大小写处理，修正重发提示、后台返回后的倒计时和频繁请求后的等待时间。

## 1.0.0+3 蒲公英更新说明

新增中国大陆手机号注册、密码登录和找回密码，保留邮箱功能。注册时先验证账号再设置密码。英文界面仅开放邮箱注册，已有手机号账号仍可登录。易盾无感验证通过时不弹窗。

## 打包流程

进入 [Actions → Mobile packages](https://github.com/tangeai/xiaotai-app/actions/workflows/mobile.yml)，选 main，点击 Run workflow。默认只做测试包，勾选 sign 才尝试正式签名。推送 v* 标签自动尝试签名，标签提交须已合入 main，名称须匹配 pubspec.yaml 的版本，例如 1.0.0+8 对应 v1.0.0 或 v1.0.0+8。发版前先递增构建号。

登录 GitHub，在运行详情的 Artifacts 中按版本和平台下载，保留 14 天。两端独立执行。流程不创建 Release，也不上架。公开仓库的产物可被外部用户下载，请勿打入私密数据。

| 平台 | 未请求签名或该端签名材料全空 | 签名齐全 |
| --- | --- | --- |
| Android | debug-test.apk，调试签名，仅供测试 | signed.apk、signed.aab |
| iOS | unsigned-test.app.zip，无签名真机应用，不能直接安装或用于模拟器 | signed.ipa，仅供 App Store Connect 分发 |

## 配置

在 Settings → Environments 预先建立 mobile-signing，限制部署来源为 main 分支和受保护的 v* 标签，配置必需审核人，审核提交及工作流后再批准。用仓库规则限制标签创建与修改。签名 Secrets 仅放在此环境，勿放在仓库级或 mobile-test 环境。二进制文件采用单行 Base64。请勿提交证书或密码。

- Android 需要 ANDROID_KEYSTORE_BASE64（正式 JKS）、ANDROID_STORE_PASSWORD、ANDROID_KEY_ALIAS、ANDROID_KEY_PASSWORD。禁止使用调试证书。
- iOS 需要 IOS_P12_BASE64（含私钥的 Apple Distribution 证书）、IOS_P12_PASSWORD（非空）、IOS_PROFILE_BASE64（同团队、包含该证书且匹配 `chat.xiaotai.app` 的 App Store 描述文件）。从描述文件读取 Team ID。
- 若 TiRTC Maven 需要鉴权，请配置只读的 TIRTC_MAVEN_USERNAME 和 TIRTC_MAVEN_PASSWORD，普通 CI 也使用这两个仓库 Secrets。

首次签名前，在 Apple Developer 核对显式 App ID `chat.xiaotai.app`、团队和所需能力，在 App Store Connect 核对应用记录及简体中文名称「探鸽小钛」。按新 ID 生成并更新描述文件。核实 TiRTC 授权、验证码等第三方服务是否限制 iOS Bundle ID，如有则更新绑定并真机验证登录和通话。Android 同样需核实 SDK 包名和正式证书绑定。

请求签名时，某端材料部分缺失或无效会导致该端失败。CI 在 flutter pub get 后执行 bash .github/install-pods.sh，使用 pod install 读取 ios/Podfile.lock。下载连接重置等网络错误最多重试两次，依赖版本冲突会直接失败。升级 TiRTC 时同步更新并提交锁文件。Android CI 使用 JDK 17。

## 版本验收与发布说明

1. 在 main 上确认 Flutter CI 四项检查通过，核对版本、构建号与本次提交。正式版本使用带说明的受保护标签，例如 v1.0.0+8。一个正式版本对应一个标签，不移动旧标签。
2. 在 Mobile packages 的运行摘要核对提交 SHA 和各文件的 SHA-256。解压下载的 Actions 归档后，在对应目录执行 `shasum -a 256 -c SHA256SUMS`，并与摘要比对。SOURCE.txt 记录构建提交。
3. 确认本次要分发的平台产物标注 signed，记录安装、升级、登录和关键功能的真机验证结果，列明未测范围。任一端仅有测试包时，不得将其列为正式产物。
4. 发布 GitHub Release 时，沿用标签作为版本标题，按[发布说明模板](../.github/release_notes_template.md)记录变动、兼容性、渠道和校验值。源码压缩包无法直接安装。AAB 与 App Store IPA 应通过对应分发渠道处理，勿直接作为用户安装包。

## 先发布 GitHub Release，再手动分发 Android 至蒲公英

Android `chat.xiaotai.app` 按新应用分发，与旧包 `com.tangeai.thingconnect` 可并存，无法覆盖安装或自动继承登录状态。禁止复用旧短链 `xiaotaichat` 和旧 App Key。[新应用下载页](https://www.pgyer.com/xiaotaichat-android) 首版为 `1.0.0+4`，采用公开安装。`.github/pgyer.py` 固定短链和 App Key 的 SHA-256 摘要（原文无换行，小写十六进制）。不会创建 GitHub Release、提交商店或向蒲公英发送 AAB、iOS、调试包或未签名包。

1. 发布前在蒲公英后台检查新应用的全部构建（含处理中），在各 Android 商店、App Store Connect 和 TestFlight 核对已提交版本及构建号。公开页和保留的 Actions 产物无法证明未占用。若已用或记录冲突，暂停并请负责人核实。以待发版本 `pubspec.yaml` 中 `X.Y.Z+N` 的 N 为准，确认蒲公英当前 Android versionCode 严格小于 N（本次 `1.0.0+9` 须小于 9）。勿用页面展示序号代替 versionCode。
2. 仅在发布获批且合入后的 main 提交通过 Flutter CI 后，记录该合并提交的完整 SHA，只在该提交上创建一个受保护的附注标签。禁止使用 PR 头提交或旧标签。按待发版本确定完整标签 `vX.Y.Z+N`（本次为 `v1.0.0+9`），将核准的标签名赋给 shell 变量 `TAG`。推送标签只申请双端打包签名，不上传。按上文核验产物与真机结果，本地同步标签后用 `git rev-parse "refs/tags/${TAG}^{commit}"` 确认结果与记录的 SHA 一致。
3. 在本仓库以该标签正式发布 GitHub Release，取消预发布，确认已发布且有发布时间。发布本身不会触发分发。禁止移动、删除或复用标签，分发期间保持 Release 不变。
4. 仅执行一次 Mobile packages → Run workflow，优先选择该标签，勾选 `sign`、`publish_pgyer` 和 `android_only`，可填写公开的 `release_notes`。或在同一 shell 中核对 `TAG` 与正式 Release 标签一致后，改用 `gh workflow run mobile.yml --ref "${TAG:?请先设置核准的完整标签}" -f sign=true -f publish_pgyer=true -f android_only=true`。不要同时从 main 再发一次。若选 main，只查完整 `vX.Y.Z+N`，且 main 必须仍在同一 SHA。短标签 `vX.Y.Z` 仅在直接选择它运行时按原名查询。
5. 审批前确认本次运行的 SHA。手动运行会重新构建，须核对本次签名包摘要，不假设和第一次打包逐字节相同。分发任务只依赖 Android，iOS 失败不阻止上传。若同时需要 IPA，可取消 `android_only`，也可另跑仅签名任务，勿再次勾选分发。

上传前，`.github/check_release.py` 用只读权限按确切标签查询本仓库正式 Release，读取 Git ref 并逐层解析附注标签，核对最终提交、本次 GITHUB_SHA 和签名包 SOURCE.txt。轻量标签直接核对提交。不依据 latest 或 target_commitish。API 异常、缺失、草稿、预发布、尚未发布或来源不一致均终止。缺少当次 signed 归档也会失败。不得改跑旧版工作流绕过检查。

### 仅发布 Android

按上述顺序选择对应标签或同提交的 main，再运行 Mobile packages → Run workflow。确认线上构建号比 pubspec.yaml 小，再按需勾选以下选项。只发 Android 无需配置任何 iOS Secret。

| 用途 | android_only | sign | publish_pgyer |
| --- | --- | --- | --- |
| Android 调试包 | 勾选 | 不选 | 不选 |
| 仅验证正式签名 APK 和 AAB，不上传蒲公英 | 勾选 | 勾选 | 不选 |
| 正式 APK 分发至蒲公英 | 勾选 | 勾选 | 勾选 |

分发前请核对现网 APK 与正式证书是否一致。蒲公英应用详情未提供可比对的证书指纹，同包名升级前仍需独立确认现网签名。若 Android 签名材料缺失，分发步骤找不到当次正式归档即失败，不会改用测试包。

### 从旧包迁移

在 `pgyer-production` 中将 `PGYER_APP_KEY` 换成新应用的 App Key，确认 `PGYER_API_KEY` 可访问新应用、`ANDROID_CERT_SHA256` 与首版正式签名一致。将 `PGYER_INSTALL_TYPE` 设为 `1`，移除 `PGYER_INSTALL_PASSWORD`。不要重发 `+4`。下次正式分发后核对运行摘要和新下载页的版本，并在已安装首版的设备上验证覆盖升级。

### 首次启用

先配置上文的 mobile-signing。到 Settings → Environments → New environment 创建 **pgyer-production**，仅允许 main 分支和受保护的 v* 标签，配置必需审核人并禁止自行批准。确认两个环境的保护规则生效后，再分别添加 Environment secrets。不要在 Repository secrets 或组织级别放置同名密钥。首次上线前由应用管理员核对现网包名、签名证书和安装权限，避免覆盖安装失败或放宽访问。

| pgyer-production 环境 Secret | 用途 |
| --- | --- |
| PGYER_API_KEY | 有权访问目标应用的蒲公英 API Key |
| PGYER_APP_KEY | 目标 Android 应用的 App Key，不能填短链接或某次构建的 Build Key |
| ANDROID_CERT_SHA256 | 经管理员确认的正式 APK 签名证书 SHA-256 指纹，允许冒号分隔 |
| PGYER_INSTALL_TYPE | 与现网一致的安装方式，1 公开、2 密码、3 邀请。无默认值 |
| PGYER_INSTALL_PASSWORD | 仅方式 2 必填，沿用现网安装密码，其他方式请移除此项 |

蒲公英详情接口未保证返回安装方式。管理员须在后台确认并同步安装方式和密码，接口返回方式时流程会检查是否一致。流程不设置下载有效期，不更改渠道。保护规则如要求审批，相应任务须经指定人员批准才能继续。

### 核验与失败处理

分发只下载本次运行对应的 Android signed 归档，检查提交、摘要、正式签名证书、调试标志、包名及版本。通过 [应用查询接口](https://www.pgyer.com/doc/view/api_app) 比对 App Key 和短链接指向的版本，再按[快速上传流程](https://www.pgyer.com/doc/view/api_upload)获取凭证并单次上传。只对处理中状态每 5 秒查询，最多约 3 分钟。发布结果和短链接均匹配后，运行摘要才显示下载链接。

分发串行执行，旧构建号和重复构建号会被拒绝。遇到超时、网络错误或短链接尚未刷新，请先到后台核对版本列表和实际下载页。若已经发布，不重跑分发。仅在确定未上传且没有待处理任务后，排除故障，在原 SHA 重跑失败任务。若归档过期，按原标签重新手动构建分发一次。离线验证命令为 `python3 -B .github/test_release.py` 和  `python3 -B .github/test_pgyer.py`。

## iOS 模拟器构建与回归

使用 Apple Silicon、完整 Xcode 和 CocoaPods。先运行 `xcode-select -p`，确认系统默认开发目录指向完整 Xcode。仅给终端设置 DEVELOPER_DIR 时，Dart 原生依赖的构建子进程可能仍使用 Command Line Tools。使用 `flutter pub get`、`bash .github/install-pods.sh`、`bash test/ios/check_iosurface.sh` 和 `flutter build ios --simulator --debug` 验证。模拟器目标为 arm64、iOS 15 及以上，真机目标未改。

Pod 安装时核对 TiRTC Flutter 2.5.0 插件文件摘要，在忽略的 Pods 目录生成编译副本，移除上游模拟器亮度采样。仅模拟器对缺失 IOSurface 的 BGRA 和 NV12 进行转换。修改兼容函数后重新运行安装脚本。升级插件时先核实上游行为，检查能否删除适配，再更新摘要和测试。禁止提交生成副本或修改 pub 缓存。

本轮交互范围见[回归清单](parity/regression-6.md)。
