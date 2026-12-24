# 默认分支强制交付门禁与 TiRTC 2.5.0 升级收尾

## 计划元数据

- 类型：`infra`
- 状态：`ready`
- 形成日期：2026-09-22
- 基线：`master` / `a79becf`
- 权威远端：`origin`，即 `https://gitlab.tange-ai.com/xuejing/flutter-thing-conenct.git`
- 执行入口：`$exec-plan docs/plans/infra.default-branch-delivery-gate.md`
- 工程 owner：维护 Flutter 工程、GitLab CI 与发布检查的开发负责人
- 资格验证 owner：持有测试账号、在线设备、Android/iOS 真机与签名权限的发布或测试负责人

## 背景与目标

### 当前事实

- 权威远端和 `origin/HEAD` 分别是 GitLab 与 `master`。仓库没有 `.gitlab-ci.yml`，因此权威远端目前没有仓库内定义的 pipeline。
- `.github/workflows/flutter_ci.yml` 具备 format、analyze、普通 `flutter test`、发布预检和 Android/iOS 构建，但本地没有 GitHub remote、镜像同步或 GitHub 合并路径证据；它当前不能证明或强制 GitLab `master` 的交付。
- TiRTC 2.5.0 升级提交 `9627307` 和后续释放修正 `a79becf` 已经直接位于 `master`。本计划处理的是升级收尾，不把它描述成尚未发生的版本升级。
- `pubspec.yaml` 与 `pubspec.lock` 已解析 `tirtc_flutter 2.5.0`，但 `ios/Podfile.lock`、发布清单及需求/架构文档的当前版本事实仍为 2.3.1。
- 本轮官方 TiRTC 文档刷新结果为 `HIT_304`，`docset_version=sha256:add27fd3b5b3734cc8e8273cb18d481b41f174cc3c6635fc500f459f83649601`。官方 2.5.0 Release Notes 和本地解析到的 2.5.0 包均声明 Android、Darwin、OHOS native 依赖为 2.5.0。
- 被忽略的 `ios/.symlinks/plugins/tirtc_flutter` 仍指向本机旧 2.4.1 缓存；它不是仓库事实。执行时必须从 `pubspec.lock` 指向的包重建生成依赖，不能据此判断候选版本。
- 现有 controller、widget 和 `integration_test/core_flow_test.dart` 使用 `FakeRtcSession`，可以证明 App 层状态与页面流程，不能证明真实 `TiRtcSession` 的 native 闭包、释放返回码、重入连接或真机媒体结果。

### 目标

1. 在权威 GitLab 上建立对 merge request（MR）和 `master` push 生效的最小 pipeline，并通过 protected branch、合并结果 pipeline 与独立治理批准，使普通交付角色不能绕过必需 job。
2. 让发布预检从工程实际依赖解析 Flutter 包与 Android/iOS native 身份，拒绝 lock 和当前发布事实漂移。
3. 以“TiRTC 2.5.0 升级收尾 MR”作为首条真实受控路径：新增 checker 必须先在真实旧 lock/文档上失败并使 MR 不可合；同一 MR 修正后转绿、合入，再由 `master` pipeline 复验。
4. 为 `a79becf` 涉及的 App wrapper 释放风险建立最近责任边界证明，同时准确保留 native-only 和真机资格缺口。

### 非目标

- 不重命名 `master`，不改写 Git 历史。
- 不新增业务功能，不改变 Token 服务、设备协议、stream 10/11/14 或公开 HTTP 合同。
- 不把 mock、双端编译或 no-codesign build 描述成真实 `CONNECTED / MEDIA_PLAYING / TALKBACK`。
- 不重写历史实施报告；带日期的报告保留当时版本和证据。
- 不引入新的覆盖率阈值、测试平台、发布看板或采用遥测。
- 不在本计划形成阶段推送分支、创建 MR、修改 GitLab 设置、发布生产制品或完成最终产品接受；这些外部操作仍需执行时的权限与授权。

## 关键边界与已定决策

### 权威托管与 CI

- 以当前唯一 remote `origin` 的 GitLab 工程作为 canonical delivery host。除非执行时取得 GitHub 镜像、同步方向和合并入口的明确证据，否则 `.github/workflows/flutter_ci.yml` 只视为历史非权威配置。
- 新增 `.gitlab-ci.yml`，保留与现有 workflow 等价的三个责任：`quality`、Android build、iOS build。具体 job 名可服从工程命名，但 required jobs 必须稳定且可绑定到 GitLab merge checks。
- pipeline 必须覆盖 merged-results MR pipeline、默认分支 push 和手动 web pipeline；存在并发合并时启用 merge train。普通 source-branch pipeline 不能替代合并结果 pipeline，合并后 master pipeline 也不能替代交付前门禁。
- 执行前先只读核验 GitLab runner 与项目设置。Linux runner 应承载 quality/Android；iOS 必须使用可运行 Flutter/Xcode/CocoaPods 的 macOS runner。没有可信 macOS runner 时，不用 Linux 编译或旧 GitHub YAML冒充 iOS job，记录 blocker 和所需 runner 标签/owner。
- 角色分为普通交付与治理两类：Developer/普通 Agent 只能提交 topic branch 和 MR；专门 Maintainer/Owner 只维护门禁、审批门禁文件和执行合并，不作为普通变更作者。平台管理员能修改项目规则是固有治理例外，不纳入“普通交付不可绕过”的技术承诺，但必须有独立身份和审计记录。
- GitLab 外部设置至少要求：`master` protected；`Allowed to push` 对所有人类项目角色为 `No one`；force-push 关闭；普通变更只能经 merged-results pipeline 成功的 MR 合入；“skipped pipelines are considered successful”关闭；作者/committer 不能自批；新 push 重置批准。若确有自动化账号，只允许创建/更新 MR，不授予直接写 `master` 的 token。
- `.gitlab-ci.yml`、release checker、checker tests、`.gitlab/CODEOWNERS` 和本 Plan 属于门禁文件，最终由目标分支中已经生效的 Code Owner 规则保护；MR 作者或提交者不能满足该批准，也不能在 MR 中编辑项目 approval rule。
- 首个 MR 采用固定 bootstrap：在创建 MR 前，治理身份先建立项目级 approval rule，要求独立治理批准，启用 `Prevent editing approval rules in merge requests`、禁止作者/committer 自批并在新 push 后重置批准。bootstrap MR 只种入基础 `.gitlab-ci.yml`、`.gitlab/CODEOWNERS` 和本 Plan，由这条预先存在的项目规则保护。bootstrap 合入、CODEOWNERS 已位于 `master` 后，关闭任何此前创建的候选 MR，再创建 2.5.0 upgrade-completion MR。
- 执行者先只读取得 GitLab tier/version、merged-results/merge train、项目 approval rule/Code Owner、protected branch 和 skip-pipeline 设置能力。若实例无法在首个 MR 前建立不可由 MR 覆盖的独立 approval rule，或无法强制目标分支 Code Owner 批准，则完整 DOD 阻塞；不临时改用同一 MR 内新增的 CODEOWNERS。任何远端修改都需要明确授权。

### 版本权威与一致性

- App 直接依赖和 resolved version 分别由 `pubspec.yaml`、`pubspec.lock` 持有。
- Flutter 包内容以 `pubspec.lock` 解析出的包为准，核对包内 `pubspec.yaml`、`CHANGELOG.md`、Android `build.gradle` 和 iOS podspec。`.dart_tool`、`.flutter-plugins-dependencies` 与 `.symlinks` 只用于重建后的定位，不提交、不作为长期真相源。
- native 版本不默认与 Flutter 包版本做字符串相等比较；先读取包对 Android/iOS 的正式声明，再验证两端解析结果。当前 2.5.0 恰好声明 native 2.5.0。
- `docs/release-checklist.md` 是当前候选身份的唯一文档 owner，纳入机械一致性检查。需求/架构文档中的版本数字改为带日期的设计基线或链接到 release checklist，不再平行声明“当前 SDK”；历史实施报告不参与机械相等检查。
- 若执行当日官方资料、包内容和平台声明冲突，停止宣称 `DOCS_READY/INTEGRATED`，保留包版本、checksum、差异和复现入口，交由 SDK owner 决定取得修正版还是回退到已验证版本；不得拼接跨版本 API/native 依赖。

### TiRTC cleanup 判断边界

- 不在 Plan 中预设所有非零 cleanup 结果都应“立刻中止”或“全部继续”。实施前必须基于当日官方 API、2.5.0 包 README/公开源码和可复现行为完成逐操作 outcome 表，至少覆盖：AudioInput stop/detach/dispose、Audio/VideoOutput detach/dispose、unsubscribe、Conn disconnect/dispose。
- outcome 表对每项记录：成功码；`6026` 或其它非零后的对象有效性；是否允许重试；不依赖该资源的后续 cleanup 是否必须继续；App 对外应完成、失败还是仅记录。未知项保留为 native-only 风险，不由测试暗中定义合同。
- 已确认的最小事实只有：2.5.0 README 要求停止/解绑后释放对象；dispose 返回 native code；`6026` 表示 in-use；`a79becf` 针对 VideoOutput 的瞬时 `6026` 做有界重试。测试先证明这一已知风险，再依据 outcome 表决定是否扩展到其它资源。
- 对独立资源优先完成 best-effort cleanup，不能因一个未经证明的前置失败而默认跳过全部后续释放；同时也不能把未分类的非零结果静默当作完整成功。最终状态和错误传播以 outcome 表为准。
- 不增加隐藏环境变量、测试专用产品分支或改变候选行为的 hook。若 host test 无法替换 native 对象，可增加一个最薄的内部 adapter/factory，但它必须表达现有 ownership 边界，生产路径仍调用同一公开 TiRTC API。

#### 2026-09-23 执行 outcome 表

来源为执行当日解析的 `tirtc_flutter 2.5.0` README 与公开 Dart 源码；`0` 是唯一可确认的成功码，`6026` 是 `in-use`。除 VideoOutput 的 Flutter 层异步 texture/view 释放外，包未给出通用“任意非零均可重试”的合同，因此未知结果只记录，不由 host test 外推成 native 成功。

| 操作 | `0` 后状态 | `6026` / 其它非零后的已知边界 | 本工程策略与对外结果 |
|---|---|---|---|
| AudioInput `stop` | capture/transmission 停止，binding 保留，可再次 `start` | 非零时包不更新 stopped 状态；是否可重试属 native-only | 单次 best-effort，记录 code；仍继续 detach 与其它独立 cleanup，session dispose 不向 UI 抛出 native code |
| AudioInput `detach` | 对应 connection binding 移除；未绑定按成功处理 | 仍 running 时包明确返回 `6026`，对象与 binding 仍有效；应先成功 stop 再重试，不盲重试 | 当前顺序固定为 stop 后 detach；单次记录，随后 dispose 会再次以 `6026` 拒绝仍在使用的对象 |
| AudioInput `dispose` | host 对象释放；重复 dispose 返回 `0` | running 或仍有 binding 时包明确返回 `6026`，对象仍有效 | 单次记录；未知/在用结果不阻断 Audio/VideoOutput 与 connection 的独立 cleanup，不宣称 native 已释放 |
| VideoOutput `detach` | media source 解绑并启动异步 texture host 解绑 | 非零时对象仍由 wrapper 持有；包未声明通用重试合同 | 单次记录并继续 dispose；detach 失败不跳过其它资源 cleanup |
| VideoOutput `dispose` | output/texture ownership 释放；重复 dispose 返回 `0` | snapshot、mounted view、texture bind/unbind/release 仍在进行时明确返回 `6026`，同时触发异步 release；稍后重试有效 | 仅对 `6026` 做 50 次、每次 20ms 的有界重试；其它非零不重试；最终 code 记录，随后仍清理 AudioOutput/connection，session 对外完成但不把非零写成成功 |
| AudioOutput `detach` / `dispose` | detach 回到 idle；dispose 成功后对象标记 released | 返回 native code；包未公开分类后的对象有效性或重试规则 | 每项单次 best-effort、记录 code；继续后续独立 cleanup |
| Conn `unsubscribeVideo` / `unsubscribeAudio` | 对应订阅解除 | 返回 native code；包未公开 `6026` 的专门语义 | 每项单次 best-effort、记录 code；继续 output detach 和 disconnect |
| Conn `disconnect` / `dispose` | disconnect 断开；dispose 成功后对象标记 released | 返回 native code；包未公开通用重试规则 | 在媒体资源清理之后各尝试一次并记录；不调用 app-scope `TiRtc.shutdown()`，页面/session dispose 仍以 best-effort 完成 |

测试只把上述已确认的 Dart ownership 决策冻结下来：`6026` 有界重试、其它非零不重试、并发/重复 dispose 单 owner、旧 callback generation 失效以及新 session 独立 ownership。Android/iOS native 对象在真实设备上的最终释放与下一会话重连仍属于资格阶段。

### Runtime shutdown 决策

- 当前 `rtcRuntimeProvider` 是 App scope 的非 auto-dispose Provider；`TiRtcRuntime` 按单一 appId 初始化后供多个页面/会话复用，产品没有“运行时不再使用但进程继续运行”的既有 owner 边界。
- 本计划不把 `TiRtc.shutdown()` 放进页面/session dispose，也不为此新增 logout teardown；否则可能在其它页面对象仍存活时关闭共享 runtime。当前验证边界是：所有 session 对象离页释放、后续 session 复用同一 runtime 并能连接；移动进程退出由 OS 回收。
- 若执行调查发现 logout、账号切换、app owner dispose 或测试重建已经构成真实 runtime 终止边界，则暂停该部分并修订 Plan，明确 shutdown owner、所有 runtime-backed 对象已释放的前置、失败语义和测试。未来新增多 appId 或进程内 runtime 重建也触发单独设计。

### 状态语义

- `completed` 只表示仓库门禁、GitLab 强制性、2.5.0 收尾 MR 和计划必跑验证完成。
- `release_qualified` 不是本 Plan 状态；真机、签名和人的产品接受记录在“资格阶段结果”中。它们未完成时不阻止门禁工程任务完成，但阻止相应发布声明。

## 方案与落地路径

### 1. 预检 canonical host、runner 与 SDK 事实

1. 读取本计划、README、当前工作树、`origin`、默认分支与最近提交；保护任何非本任务改动。
2. 通过 `$tirtc` 刷新官方资料，核对 Flutter 接入指南、2.5.0 Release Notes、包 README、Android build 和 iOS podspec，不沿用本计划形成时缓存替代执行当日检查。
3. 从干净依赖解析重建 `.dart_tool`、`.flutter-plugins-dependencies` 和 iOS plugin symlink；这些生成物不提交。
4. 只读查询 GitLab 项目默认分支、tier/version、merged-results pipeline/merge train、项目 approval rule/Code Owner 能力、`Prevent editing approval rules in merge requests`、skip-pipeline 设置、protected branch / merge checks、成员角色、可用 runner tags/executor/平台及现有 CI/CD 权限。不得把本机能构建推断为远端能力。
5. 若没有 macOS runner，记录负责 owner、所需 Xcode/Flutter/CocoaPods 基线和恢复条件；不开始宣称完整双端强制门禁。可继续本地 checker、测试和 Linux job 准备。

### 2. 建立可测试的依赖与当前事实 checker

1. 重构 `tool/release_check.dart`，让核心检查接受工程根目录并返回结构化 failures；CLI `main()` 只打印结果和设置退出码。
2. 在原有安全/配置检查之外验证：
   - `tirtc_flutter` 在 app pubspec 中为精确版本，且与 `pubspec.lock` resolved version 一致；
   - `package_config.json` 指向的包内版本与 lock 一致；
   - 包声明的 Android/iOS native 版本可解析，并在当前无平台差异声明时一致；
   - `ios/Podfile.lock` 中的 TiRTC 版本与包 podspec 声明一致；
   - `docs/release-checklist.md` 的当前候选 Flutter/native 身份与解析结果一致；
   - canonical `.gitlab-ci.yml` 存在并包含 MR、`master` 与手动 pipeline 入口，以及 quality、Android Release、iOS Release 责任。
3. 为 Android job 增加 `--android-dependency-report`（或等价显式输入）：解析 Gradle Release `dependencyInsight`/resolved dependency report 中实际选中的 `com.tange.ai:tirtc` 版本，并与包声明的当前默认/工程显式覆盖预期比较。CI 环境变量、Gradle property 或 `local.properties` 导致实际版本漂移时必须非零；只检查包内默认值不算通过。
4. 新建 `test/tool/release_check_test.dart`，用临时 fixture 证明正确闭包通过，并分别拒绝 Flutter/lock 漂移、包元数据漂移、Android/iOS native 声明漂移、Android 实际 dependency report 漂移、旧 Pod lock、旧当前发布事实和缺失 GitLab pipeline 责任。fixture 不读写真实 pub cache。
5. checker 只判断编码进去的结构事实；GitLab CI Lint、runner 执行、protected branch 和 merge blocking 由远端证据判断，不用字符串扫描冒充。

### 3. 先完成治理 bootstrap，再创建 2.5.0 upgrade-completion MR

1. 取得远端写授权后，由不承担本次普通变更的治理身份先配置项目级 approval rule：至少 1 名独立治理 approver；MR 作者/committer 不可批准；新 push 重置批准；开启 `Prevent editing approval rules in merge requests`。保存设置证据后才创建首个 MR。
2. 从 `a79becf` 创建 bootstrap branch/MR，只加入本 Plan、基础 `.gitlab-ci.yml` 和 `.gitlab/CODEOWNERS`。CODEOWNERS 至少覆盖其自身、`.gitlab-ci.yml`、`tool/release_check.dart`、`test/tool/release_check_test.dart` 和 `docs/plans/infra.default-branch-delivery-gate.md`，owner 指向独立治理组/身份。该 MR 由预先存在的项目 approval rule 保护；明确记录它是建立仓库内门禁的唯一 bootstrap 例外。
3. bootstrap `.gitlab-ci.yml` 先复用现有 release check 和测试，不加入会因旧 2.3.1 Pod lock/文档失败的新 checker 规则，并使用预检确认的 runner：
   - quality：Flutter 3.41.6，执行 pub get、build_runner、format check、analyze、host tests 和 release check；
   - Android：先生成 Release `dependencyInsight`/resolved dependency report，再构建 Debug/Release，并把报告作为非敏感 job artifact；bootstrap 阶段只证明报告可稳定生成，不调用尚未加入的增强 checker 解析它；
   - iOS：在 macOS runner 构建 Debug/Release no-codesign；因基线 `Podfile.lock` 已知陈旧，bootstrap 阶段不把构建过程中临时更新 lock 当作失败或提交它，lock 稳定性从 upgrade-completion MR 修正并纳入增强 checker 后开始强制；
   - job 不使用 `allow_failure`/吞错汇总；缓存不成为结果前置。
4. 在 bootstrap MR 合入前配置 `master` 零直推/零强推、merged-results pipeline、pipeline-must-succeed、skip 不算成功和并发时的 merge train。bootstrap MR 取得独立批准、merged-results pipeline 通过后合入；确认 `.gitlab/CODEOWNERS` 已存在于 `master`，再继续。若已经创建了 upgrade-completion MR，必须关闭并从新 `master` 重建，不能指望后加的 CODEOWNERS 追溯保护旧 MR。
5. 从 bootstrap 后的最新 `master` 创建新的 upgrade-completion branch/MR，加入增强 checker 与 checker tests，并让 Android job 开始把真实 dependency report 传给 checker；此时故意保留真实旧 `ios/Podfile.lock` 和当前 2.3.1 发布事实，不制造测试专用失败。
6. 验证该 MR pipeline 针对 source + 当时最新 `master` 的合并结果，而不是只测 source branch。保存目标分支 SHA、红灯 commit SHA、MR、pipeline ID、失败 job和真实版本漂移错误；确认 UI/API 显示 MR 因 pipeline 失败不可合。
7. 再做两项拒绝探针：带 skip 指令的提交不能形成可合 MR；普通 Developer 修改/删除 `.gitlab-ci.yml`、checker、checker tests 或 CODEOWNERS 时，目标分支既有 Code Owner 规则仍要求独立治理批准，项目 approval rule 不能在 MR 中编辑。探针使用独立临时 MR/commit并关闭，不污染候选历史。

### 4. 在同一 MR 内关闭真实漂移并补 wrapper 证明

1. 从 2.5.0 包真实声明重建 iOS pods，更新 `ios/Podfile.lock`；依赖解析与构建后 tracked locks 必须稳定。
2. 更新 `docs/release-checklist.md` 的当前 SDK/native/2.5.0 身份；把需求文档与架构清单中的版本表述归类为带日期设计基线，当前候选统一链接 release checklist，不再维护第二、第三份“当前版本”。历史实施报告保持原样，必要时仅标识为历史证据。
3. 完成 TiRTC cleanup outcome 表并写回本 Plan 的执行证据。优先为 `a79becf` 的 VideoOutput 瞬时 6026 重试、重试上限、并发/重复 dispose 和后续新 session 建立最近责任边界测试。
4. 若必须增加内部 adapter/factory，限制在 `lib/core/rtc`，保持 App 层 `RtcSession` 接口不变。只有 outcome 表确认的语义才能改变产品代码或形成强断言。
5. 运行现有 host controller/widget/fake 测试，确认 pause/resume、手势取消、页面返回没有相邻回归；明确 fake 仍不证明 native cleanup。`integration_test/core_flow_test.dart` 不纳入本 Plan 的门禁或资格 DOD，仍由现有发布清单按需作为模拟器 smoke 执行；普通 `flutter test` 不得描述成已经执行它。
6. 推送同一 MR 的修正 commit，保存绿色 merged-results pipeline ID、source/target/合并结果 SHA 和三个 required jobs。确认 MR 由“因失败不可合”变成“满足 pipeline 与独立批准条件可合”；若 target SHA 变化，必须由 merge train 或新 merged-results pipeline 重新验证。

### 5. 合入并证明默认分支强制性

1. 由未参与实现的独立上下文使用 `review-code` 审查完整 change set；high/medium finding 关闭后再合并。
2. 获得合并授权后通过 MR 合入，不直接 push `master`。确认合并后的精确 `master` SHA 再次产生 pipeline，三个 required jobs 全绿。
3. 只读复核 protected branch、merged-results/merge train、skip、approval 和门禁 policy 仍生效，记录普通交付与治理主体谁可 push/merge/force-push/改规则。不得只凭 `.gitlab-ci.yml` 文本声明强制性完成。
4. `.github/workflows/flutter_ci.yml` 的删除/保留决定必须在 upgrade-completion MR 转绿前完成：没有经过证明的 GitHub 镜像消费方则删除；有镜像则记录同步方向，并明确它不替代 GitLab required pipeline，避免合并后再产生未受控仓库修改。
5. upgrade-completion MR 合入后，先把该 MR、合并 SHA、master pipeline、protected branch/权限读取结果保存到 GitLab 的不可变 URL/ID。再创建只更新本 Plan 状态与证据链接的 closure MR；closure MR 同样必须通过 required pipeline 并经 MR 合入，禁止直接 push `master`。
6. closure MR 中把本 Plan 状态更新为 `completed`，记录 upgrade-completion 的 red/green pipeline、合并后 master pipeline、权限证据和独立 review 结论。工程完成以 closure MR 合入为准；不要求在已合并文件中预知 closure merge 自己的最终 pipeline ID。

### 6. 资格阶段：真实设备接受 2.5.0 候选

该阶段决定候选能否发布，不决定门禁工程任务是否完成。资格 owner 在具备账号、在线设备、真机和签名权限后执行：

1. 记录候选 commit、App/Flutter/TiRTC Flutter/native 版本、制品摘要、设备/OS 和时间。
2. 从真实 UI 完成登录、选设备、初始化、连接、音频 playing、视频 rendering 和设备端 stream 14 实际播放。
3. 覆盖首次麦克风授权、拒绝/永久拒绝、前后台、网络切换、页面返回以及 Android/iOS 各连续进出实时页 20 次；验证下一会话仍可连接。
4. 必要时上传同一次复现的脱敏日志并记录 `logId`，不在 Plan 写 Token 或密钥。
5. 发布时再完成 Android 正式签名 AAB/覆盖升级和 iOS Archive/Validate/覆盖升级。无权限时保持资格未通过，不把 no-codesign build 越级描述。

## 改动范围

### 预计修改

- `.gitlab-ci.yml`：权威 MR/default branch/manual pipeline，三个必需责任和 runner tags。
- `.gitlab/CODEOWNERS`：在 bootstrap MR 中种入，保护其自身、CI、checker、checker tests 和本 Plan；项目级 approval rule 位于 GitLab 设置并在首个 MR 前生效。
- `.github/workflows/flutter_ci.yml`：在 upgrade-completion MR 内删除，或在有真实镜像证据时保留并明确非权威边界。
- `tool/release_check.dart`：依赖闭包、Android 实际 resolved dependency report、当前发布事实和 GitLab pipeline 结构检查，可测试入口。
- `test/tool/release_check_test.dart`：正例与定向漂移负例。
- `ios/Podfile.lock`；`pubspec.lock` 仅在干净解析确有变化时更新。
- `lib/core/rtc/tirtc_session.dart` 及必要的最薄内部 adapter/factory；仅消费 outcome 表确认的语义。
- `test/core/rtc/`：VideoOutput 6026、并发/重复 dispose、下一 session 的最近责任边界证明。
- `docs/release-checklist.md`、需求文档、架构清单：当前候选身份与验证边界。
- 本 Plan：outcome 表、red/green pipeline、远端规则、执行状态和资格结果。

### 外部状态

- GitLab protected branch、merged-results/merge train、项目 approval rule/Code Owner、skip 设置、runner 和 MR/pipeline；先读后写，修改、push、创建/合并 MR 都需要相应授权。
- Android/iOS 正式签名与真实设备资格；由持有凭据和设备的 owner 执行。

### 明确不修改

- Token 签发、服务端权限、设备端协议、stream ID、业务页面信息架构。
- 历史 commit、tag 和历史报告中的当时结果。
- App scope runtime 生命周期；除非执行调查证实存在进程内终止 owner 并先修订 Plan。

## DOD 与验证

### Definition of Done

- 权威 GitLab 存在 merged-results MR、`master` push 和手动 pipeline；quality、Android、iOS 三个责任都有可用 runner、失败传播和 required merge condition；并发合并使用 merge train。
- `master` protected，所有人类项目角色无直接 push，force-push 关闭，自动化账号没有直写 token；普通交付作者不能用 skip、自批、编辑 approval rule 或修改仓库内 CI/checker/CODEOWNERS 绕过独立治理批准。平台管理员固有改规则能力作为审计化治理例外单列。
- 执行证据包含：首 MR 前已生效且不可由 MR 编辑的项目 approval rule；经独立批准合入的 bootstrap MR；CODEOWNERS 已位于 master；随后新建的 2.5.0 upgrade-completion MR 针对最新 target 的真实红灯不可合、修正后 merged-results 绿灯可合和合并后 `master` 绿灯。
- 发布预检对正确候选返回 0；对 Flutter/lock、package/native、Android 实际 resolved version、Pod lock、当前发布事实和 GitLab pipeline 结构漂移分别返回非零并定位期望/实际值。
- 干净解析后，Flutter 包、包内 Android/iOS native 声明、iOS Pod lock 和当前发布事实形成可解释的 2.5.0 闭包，双端构建后 tracked locks 无变化。
- cleanup outcome 表有来源、有 unknown 边界；测试拒绝 `a79becf` 所针对的瞬时 6026 重试缺失、无界重试、并发重复释放和 wrapper 层旧会话污染，不把 native-only 结果外推。
- 本地必跑验证、GitLab upgrade-completion MR pipeline、合并后 master pipeline、closure MR pipeline 和独立代码复核均通过。
- 工程门禁状态与真机/签名发布资格分别记录，不互相冒充。

### 测试设计结论

最小充分证明分为五层：checker fixture 证明拒绝能力；真实 stale lock/docs 证明 GitLab MR 会被目标错误阻断；host wrapper 测试证明 Dart ownership 决策；双端 runner build 证明交付闭包；真机资格证明真实媒体与系统资源。每层只声明自身边界。

### Plan 必跑验证矩阵

| 责任 | Setup / Action | 观察终点与通过信号 | 必须拒绝的错误 | Owner / 入口 |
|---|---|---|---|---|
| Flutter 依赖身份 | fixture 提供 app pubspec、lock、package_config、包内 pubspec；逐项制造漂移 | 正确闭包通过；每类漂移非零并报告期望/实际 | 只输出版本仍返回 0 | `test/tool/release_check_test.dart` |
| native 闭包 | fixture 提供 Android 声明、iOS podspec、Podfile.lock；改变任一版本 | 允许有依据的平台差异；当前一致声明与 lock 通过 | 机械等同 Flutter/native；忽略旧 Pod lock | 同上 |
| Android 实际解析 | fixture 提供正常/被环境或 Gradle property 覆盖的 Release dependency report | 报告中的 selected `com.tange.ai:tirtc` 等于预期；漂移失败 | 只看包内默认 2.5.0、实际构建旧版仍放行 | 同上；真实报告由 Android job 生成 |
| 当前发布事实 | fixture 改写 release checklist 当前字段 | 当前事实一致通过、漂移失败；历史报告不误报 | 旧当前清单漏报或历史证据误报 | 同上 |
| GitLab pipeline 结构 | fixture 缺 MR/default/manual rule、job 或 Release build | 完整责任通过，缺失项失败 | 继续把 GitHub YAML 当 canonical | 同上；远端语义另由 CI Lint/API 证明 |
| 真实 MR 红灯 | MR 首版含 checker，保留真实旧 Pod lock/docs | pipeline 在真实漂移处失败，MR 被规则阻断 | fixture 会失败但真实仓库仍可合 | GitLab pipeline + MR 状态 |
| 合并结果绑定 | merged-results pipeline 记录 source/target/result SHA；target 更新后重跑或进 merge train | 只有针对最新 target 的合并结果全绿才可合 | source branch 绿灯、合入后才发现冲突 | GitLab MR/merge train |
| RTC 已知 6026 风险 | adapter 让 VideoOutput 前 N 次返回 6026 后成功 | outcome 表允许范围内有界重试，只有一轮 owner 释放 | 首次失败即假成功、无限重试 | `test/core/rtc/` host test |
| RTC 上限/并发/重入 | 达到上限；并发/重复 dispose；创建下一 session | 结果符合 outcome 表；无重复 native owner 操作；wrapper 不接收旧回调 | 测试自行定义未知 native 语义、重复销毁、旧回调污染 | 同上；真实连接留真机资格 |
| App 相邻回归 | 运行现有 host live controller/page fake tests | pause/resume、手势取消、返回页面保持 | wrapper 调整破坏 App 状态机 | `flutter test`；fake 边界明确 |
| 双端闭包 | GitLab Linux/macOS runner 干净解析和 Debug/Release build | 四次构建成功；release check 输出身份；tracked locks 无 diff | 本地成功替代 runner、build 暗改 lock | GitLab jobs |
| 治理 bootstrap | MR 前建立不可由 MR 编辑的独立 approval rule；bootstrap MR 种入 CODEOWNERS/基础 CI；合入后重建候选 MR | bootstrap 有独立批准；CODEOWNERS 已在 target；旧候选 MR 已关闭 | 同一 MR 新增 CODEOWNERS 保护自己、作者自批 | GitLab governance owner / API 或 UI 记录 |
| 远端强制性 | 查询 protected branch/approval/skip 设置；执行失败、skip 和门禁文件修改探针 | 普通交付角色无法直推、强推、自批、skip、编辑 approval rule 或无治理批准弱化关键 job | 只有 YAML 或绿灯，没有实际阻断证据 | GitLab governance owner / API 或 UI 记录 |
| 证据回写 | upgrade MR 合入并取得 master pipeline 后创建 closure MR | closure MR 只回写不可变证据与 completed 状态，且自身 required pipeline 通过 | 直接 push Plan、已合并 MR 外继续改仓库 | GitLab closure MR |

fixture 使用临时目录并在测试后删除，不修改真实 lock、缓存或文档。RTC adapter 在 tearDown 关闭 controller/stream；重试通过可注入 delay/clock 或短零延迟验证，不用固定长 sleep。

### Plan 必跑命令

本地或 runner 可使用等价入口，但不得删除证明责任：

```bash
flutter pub get
dart run build_runner build
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze
flutter test test/tool/release_check_test.dart
flutter test test/core/rtc
flutter test
dart run tool/release_check.dart
(cd android && ./gradlew app:dependencyInsight --configuration releaseRuntimeClasspath --dependency com.tange.ai:tirtc > ../build/android-tirtc-dependency.txt)
dart run tool/release_check.dart --android-dependency-report build/android-tirtc-dependency.txt
flutter build apk --debug
flutter build apk --release
flutter build ios --debug --no-codesign
flutter build ios --release --no-codesign
git diff --exit-code -- pubspec.lock ios/Podfile.lock
```

Linux runner 执行 quality/Android，macOS runner执行 iOS；所有命令退出 0，且候选身份一致。形成 Plan 时未执行这些命令，不能视作已有通过证据。

### 资格阶段验证

- Android/iOS 真机 `INITIALIZED`、`CONNECTED`、`MEDIA_PLAYING`、`TALKBACK`、弱网/前后台和 20 次进出按发布清单执行，绑定候选 SHA 与制品摘要。
- 正式签名、Archive/Validate 和升级安装只在发布候选阶段执行；未取得时记录为未验证，不改变 Plan 的工程门禁完成状态。

### 等价组与代表选择

- fixture 是 checker 拒绝能力的最低成本代表；真实旧 lock/docs 的红色 MR 证明接入和 merge blocking，两者不可互换。
- host adapter 代表 Android/iOS 共享的 Dart ownership 决策；native binding、系统媒体资源和实际释放时序不同，双端 build 与双端真机分别证明。
- Debug/Release 共享多数 Dart 行为，但打包/优化闭包不同，保留双端 Release；no-codesign 不代表签名资格。

### 停止条件与恢复

- 官方资料、实际 2.5.0 包内容或平台声明冲突：停止 SDK 收尾，记录 checksum/差异，等待 SDK owner 给出可验证制品或版本决定；通用 GitLab CI/checker 可继续。
- 无 GitLab 读取权限：本地实现可继续，远端 runner/规则保持 unknown；取得只读权限后恢复。无写/推送/合并授权时不得改变远端或声称强制门禁完成。
- GitLab 无法把所有人类角色的直接 push 设为 `No one`、关闭 force-push，或必须保留拥有直写 master token 的机器人：完整 DOD 阻塞；恢复条件是移除该直写路径，或由用户明确缩小目标并修订 Plan。
- GitLab tier/version 无法提供 merged-results pipeline；无法在首 MR 前建立不可由 MR 编辑的独立项目 approval rule；无法在 target branch 强制 Code Owner 批准；或无法关闭 skip-as-success/作者自批：完整“普通交付不可绕过”DOD 阻塞。可继续构建可见 pipeline，但不得把它标成强制门禁；恢复条件是升级/启用能力或经用户确认收窄承诺。平台管理员固有治理权限只审计记录，不视为普通交付绕过。
- 无 macOS runner：Linux job 与本地工作可继续，完整 DOD 阻塞，恢复条件是提供可运行规定工具链的 macOS runner；不以旧 GitHub workflow 代替。
- cleanup outcome 无法从官方资料或经济可复现路径确定：只测试已确认的 VideoOutput 瞬时 6026 wrapper 决策，把其它结果标为 unknown 并留真机资格，不扩大产品语义。
- 无签名凭据、账号、在线设备或真机：不阻断门禁工程 DOD，只阻断对应发布资格。
- 目标文件出现非本任务未提交改动：保留改动并暂停重叠编辑，向用户确认；不 reset/覆盖。

## 当前状态

- 状态：`ready`
- 独立复核：计划形成阶段前四轮 `changes_required` 已关闭；第五轮新低上下文 reviewer 对内容版本 SHA-256 `11bb3669e6666b99876c4d9a6ea11da35e2157dc274453c9978a15fe0d099b2b` 给出 `ready`，未发现会导致冷启动误实施或无法验收的 high/medium finding。实现稳定后仍需对最终 change set 重新独立复核。
- TiRTC 资料预检：按 `$tirtc` 在线复核为 `HIT_304`，`docset_version=sha256:add27fd3b5b3734cc8e8273cb18d481b41f174cc3c6635fc500f459f83649601`；官方 Flutter 2.5.0 Release Notes 与本地解析包均声明 Android、iOS/macOS、OpenHarmony/HarmonyOS 原生依赖统一为 2.5.0。
- 本地依赖闭包：干净 `flutter pub get` 后，app/lock/package metadata、Android 声明、iOS podspec、更新后的 `ios/Podfile.lock` 与发布清单均为 2.5.0；真实 Gradle Release `dependencyInsight` 选中 `com.tange.ai:tirtc:2.5.0`。
- 本地验证（2026-09-23）：`flutter analyze` 通过；`flutter test` 共 214 项通过；checker fixture 10 项与 RTC 目录 12 项均通过；`flutter build ios --release --no-codesign` 通过并产出 53.4MB Runner.app；`flutter build apk --release --no-tree-shake-icons` 通过并产出 101.8MB APK。标准 Android Release 的 icon tree shaker 子进程在本机两次以 exit `-9` 被终止，未验证标准命令通过。
- 已完成：本地依赖版本检查及测试、发布文档迁移、RTC 释放行为记录与测试。
- 尚未实施：GitLab CI、远端设置、MR/pipeline 和资格验证变更。
- 人工接受：Plan 接受不等于实施授权、远端写入授权、发布资格或最终产品接受。
