# REL 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-REL-001

**包与名称** · `REQ-REL-01` · L0 / L1 · 已自动化

- **前置**　合成清单和依赖树
- **步骤**　运行预检，替换依赖版本、包名、双语名称或证书模拟结果
- **预期**　一致通过，漂移或缺失拒绝
- 三端红线见[统一标准](../README.md#ui)。无交互界面，核对中文「探鸽小钛」和英文「XiaoTai」桌面名称。
- **脚本路径**　[release_check_test.dart](../../../test/tool/release_check_test.dart)<br>[test_app_names.py](../../../.github/test_app_names.py)<br>[test_pgyer.py](../../../.github/test_pgyer.py)<br>[release_check.dart](../../../tool/release_check.dart)

### TC-APP-REL-002

**来源与权限** · `REQ-REL-01` · L0 / L1 · 已自动化

- **前置**　实际工作流片段、模拟 git
- **步骤**　模拟普通分支、标签推送及签名请求，令 main 祖先检查分别返回 1、128，再注入重复 publish=true
- **预期**　普通分支不分发，标签推送不分发，成功时 publish、version、sign 逐行唯一精确，重复拒绝，失败均非零退出且输出为空
- 三端红线见[统一标准](../README.md#ui)。无交互界面，核对中文「探鸽小钛」和英文「XiaoTai」桌面名称。
- **脚本路径**　[test_pgyer.py](../../../.github/test_pgyer.py)

### TC-APP-REL-003

**正式发布核验** · `REQ-REL-01` · L0 / L1 · 已自动化

- **前置**　模拟 API 与 SOURCE 清单
- **步骤**　轻量和双层附注标签指向相同提交，再换末端 SHA、循环引用、草稿、预发布、超时和错误来源。在内存修改工作流文本，模拟忽略校验或无条件上传
- **预期**　同提交正式版通过，错误或无法确认均阻断，校验为独立必成功步骤，上传依赖其成功，忽略错误或强制上传均被断言拦截
- 三端红线见[统一标准](../README.md#ui)。无交互界面，核对中文「探鸽小钛」和英文「XiaoTai」桌面名称。
- **脚本路径**　[test_release.py](../../../.github/test_release.py)

### TC-APP-REL-004

**提审证据** · `REQ-REL-01` · L0 / L1 · 待补齐

- **前置**　同一分支头的两组运行
- **步骤**　核对 PR 头、Flutter 四任务、Mobile 双平台及跳过分发的结论
- **预期**　同 SHA 全绿且无冲突才送审，CI 结果关联仍须人工核验
- 三端红线见[统一标准](../README.md#ui)。无交互界面，核对中文「探鸽小钛」和英文「XiaoTai」桌面名称。
- **脚本路径**　暂无，按步骤核验
