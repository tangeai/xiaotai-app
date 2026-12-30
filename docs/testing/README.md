# Flutter APP 测试指南

按产品维护的 `feature-req-matrix.md` v1.0 编号，验收采用 `tri-platform-prd.md` v1.0 与 `team-workflow.md` SOP v1.2。先查[需求覆盖与重测](req-coverage.md)，再按[冒烟清单](smoke-checklist.md)登记结果。

[鉴权](test-cases/AUTH.md) · [设备](test-cases/DEV.md) · [实时](test-cases/LIVE.md) · [对讲](test-cases/TALK.md) · [遥控](test-cases/CTRL.md) · [通讯](test-cases/CALL.md) · [AI](test-cases/AI.md) · [识别](test-cases/REC.md) · [我的](test-cases/ME.md) · [UI](test-cases/UI.md) · [发布](test-cases/REL.md)

- **L0** 每个 PR 合入和发版前必跑 14 条，逐项记录。L0 是执行优先级，可与 L1 或 L2 重叠。
- **L1** CI 回归覆盖单元、仓库契约、组件、布局、模拟 SDK、离线门禁和构建检查。基线 `11c54f29` 有 46 个 Dart 测试文件、362 项 Flutter 测试，当前 386 项，另有 Python 离线门禁 25 项、本地执行器自测 4 项、Node 7 项、CoreVideo 6 项。各框架独立计数，不能与 TC 数相加。
- **L2** 另获授权后在隔离模拟器或真机检查系统会话、权限、原生播放、麦克风、网络和安全台架。按用例前置条件执行，缺环境标未验，记录原因与复测步骤。不得用内存存储、模拟 RTC 或 CoreVideo 脚本代替冷启和硬件证据。

## 本地一键回归

在仓库根目录运行。首次使用先检查 PATH，Flutter 3.41.6 自带 Dart 3.11.4，需 Bash、Python 3.9+、Node 22。macOS 需完整 Xcode，默认用 `/Applications/Xcode.app/Contents/Developer`，自定义安装先设置 `DEVELOPER_DIR`。以下检查不调度 CI。

```bash
command -v bash flutter dart python3 node
flutter --version
dart --version
python3 --version
node --version
```

缺少命令时先把对应 SDK 的 bin 目录加入 PATH。首次需备好 Flutter 测试引擎和锁定依赖。项目目录可以是干净副本，但离线包缓存必须匹配锁文件的源。允许联网取公开依赖时用 `PUB_HOSTED_URL=https://pub.flutter-io.cn flutter pub get --enforce-lockfile` 预热。离线缺包应记录阻塞，勿改锁文件绕过。以下命令均从[本地脚本](run.py)启动，失败即停，输出分段与总耗时。

| 目的 | 一键命令 | 证据边界 |
|---|---|---|
| 快速检查 L0 | `python3 docs/testing/run.py l0` | 从追踪表提取 L0 已自动化用例对应的整份 Dart 测试文件，跑发布预检、Shell 语法及三套 Python 离线门禁 |
| PR 或发版全量 | `python3 docs/testing/run.py l1` | 含 L0 自动化范围，无需再跑 l0。增加格式、分析、全量 Flutter、[执行器自测](test_run.py)、Node 和 macOS CoreVideo，非 macOS 须另查 iOS CI |

两种模式都会离线取包、生成代码、核对 L0 编号、追踪表状态和各脚本链接，列出需另验的 TC。按[验收单示例](acceptance.md)另记 14 项结果和 L2。脚本不核实远端构建、不做系统专项。路径均相对仓库根目录，点击追踪表链接可查看源文件。

### 按需求复现

例如在[追踪表](req-coverage.md)查 `REQ-TALK-02`，其 [TC-APP-TALK-003](test-cases/TALK.md#tc-app-talk-003) 仅覆盖第 06 项中启动方法抛错后的清理。[TC-APP-TALK-005](test-cases/TALK.md#tc-app-talk-005) 在提交成功后、运行前异步失败，历史 Major 已有正式 L1 回归，待原测试独立复核。完成上面的环境准备和一次本地回归后，前两行分别检查异步与同步故障，第三行覆盖整组实时、对讲、遥控、RTC 和通用确认框。各次结果有重叠。

```bash
flutter test --no-pub test/features/live test/core/rtc --plain-name TC-APP-TALK-005
flutter test --no-pub test/features/live/live_page_test.dart --plain-name 'partial microphone start failure stops input until explicit retry'
flutter test --no-pub test/features/live test/core/rtc test/core/ui/app_confirm_dialog_test.dart
```

无输入通道的 [TC-APP-TALK-004](test-cases/TALK.md#tc-app-talk-004) 及系统麦克风仍须单独授权验证。

## CI 执行与复核

[Flutter CI](../../.github/workflows/flutter_ci.yml) 在创建或更新 Draft PR 时自动跑，检查仓库禁入文件、脚本、质量、Android 和 iOS 的 debug/release 构建及包检查。Android 用 JDK 17，iOS 用 macOS、Xcode、CocoaPods 且关闭代码签名。[Mobile packages](../../.github/workflows/mobile.yml) 需单独调度。下列命令供获授权维护者在自己的普通测试分支使用。先确认无正式发布资源冲突、同提交没有已调度的 Mobile 运行。PR 已自动触发 Flutter 时保留下方注释，执行整个保护块。手动 Flutter 运行不能替代 PR 检查。

```bash
(
  set -e
  branch=$(git branch --show-current)
  [[ "$branch" == test/* ]] || exit 1
  sha=$(git rev-parse HEAD)
  [[ "$(git ls-remote origin "refs/heads/$branch" | cut -f1)" == "$sha" ]] || exit 1
  # 仅在确需单独复跑 Flutter 时取消下一行注释
  # gh workflow run flutter_ci.yml --ref "$branch"
  gh workflow run mobile.yml --ref "$branch" -f sign=false -f android_only=false -f publish_pgyer=false
  gh run list --commit "$sha" --json workflowName,headSha,status,conclusion,url
)
```

调度异步，稍后用 `gh run list --commit "$(git rev-parse HEAD)"` 找运行，再用 `gh run view RUN_ID --json headSha,conclusion,jobs,url` 复核。Flutter 四项通过，Mobile 的 source、package-android、package-ios 通过且 distribute-android 跳过。保留 CI 内部测试构件，不做正式签名和对外分发。新提交需重新核对两组结果。不得重跑或取消他人任务。

## 安全和准出

只用合成数据、内存仓库、模拟网络及本地夹具。不要读取或提交私有目录、凭据、真实账号、密码、令牌、设备标识、私密业务内容、音视频和原始截图。脱敏证据留在受控报告，不进仓库。常规回归不接真实设备，不调用实际上传脚本，不创建标签或 Release。离线模拟验证发布规则，正式发布另须主人批准。

报告列环境、SHA、REQ、TC、预期、实际、证据和未验项。Blocker/Major 清零，Minor 由产品裁定。缺陷修复需原测试回归，超过两轮打回升级 PM。Draft 保持到独立验收、最新 CI 和技术复审完成。

<a id="ui"></a>
## 三端统一 UI 红线

| 检查项 | 标准 |
|---|---|
| 品牌与选择 | 主色 #07C160，深绿 #087A41，浅底 #EBF5EF，边 #B7E1C9 |
| 页面与文字 | 画布 #F4F7F5，卡片和顶栏 #FFFFFF，控件 #F2F5F3，悬停 #E7EEEA，边 #E3EAE6，在线边 #A8D4BE，文字 #142C29 / #5C736C / #8A948E |
| 风险与确认 | 危险 #C8332B，浅底 #FDF2F2，边 #F5C2C0。按矩阵退出确认绿、解绑红。居中卡片、标题初焦、无蓝框，中性取消与确认等宽 |
| AI 与实时 | 声明底 #EEF5FC、边 #CFE2F5、字 #2563EB，视频舞台 #101917，页面与诊断浅色 |
| 布局 | 热区含关闭键至少 44×44px，320px 与 1.6 倍字、中英文长文、13 码点名无溢出、碰撞或裁剪，按键最多两行省略 |
| 导航 | APP 和小程序用设备、我的底部双 Tab 与原生顶栏，H5 为顶部吸顶导航 |
