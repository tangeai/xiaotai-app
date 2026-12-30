# L0 冒烟清单

每个 PR 合入前和每次发版前逐项执行。先按[执行指南](README.md)跑 `python3 docs/testing/run.py l1`，快速自查可用 `l0`。再按链接补验并填写[验收单](acceptance.md)，记录 SHA、平台、通过／失败／未验及脱敏证据。混合项含 L2 或待补步骤时不能只凭 CI 打勾。

自动化覆盖其中 23 条 TC，另有 8 条待补、4 条仅 L2。第 01 项的系统冷启和第 14 项的同 SHA 结论要另查，单测数量不能换算成冒烟通过数。

- [ ] **01** 清空合成会话后冷启动，切到登录，验证协议拦截和邮箱、手机号登录。　[TC-APP-AUTH-001](test-cases/AUTH.md#tc-app-auth-001)

- [ ] **02** 杀进程冷重启仍在设备页，iOS 无 Keychain `-34018`。　[TC-APP-AUTH-002](test-cases/AUTH.md#tc-app-auth-002)、[TC-APP-AUTH-003](test-cases/AUTH.md#tc-app-auth-003)

- [ ] **03** 刷新自有和分享设备，检查在线、离线、访客标识和长名称。　[TC-APP-DEV-001](test-cases/DEV.md#tc-app-dev-001)、[TC-APP-DEV-002](test-cases/DEV.md#tc-app-dev-002)

- [ ] **04** 试额度、六位绑定、分享领取与撤权，访客无管理和解绑权限。　[TC-APP-DEV-003](test-cases/DEV.md#tc-app-dev-003)、[TC-APP-DEV-005](test-cases/DEV.md#tc-app-dev-005)、[TC-APP-DEV-006](test-cases/DEV.md#tc-app-dev-006)、[TC-APP-DEV-007](test-cases/DEV.md#tc-app-dev-007)、[TC-APP-DEV-008](test-cases/DEV.md#tc-app-dev-008)

- [ ] **05** 进实时页看画面、静音和 44px 双胶囊，横屏恢复，断线退避，403 只返回。　[TC-APP-LIVE-001](test-cases/LIVE.md#tc-app-live-001)、[TC-APP-LIVE-002](test-cases/LIVE.md#tc-app-live-002)、[TC-APP-LIVE-003](test-cases/LIVE.md#tc-app-live-003)

- [ ] **06** 单击持续对讲，再点停止，验证后台、同步抛错与异步失败清理、停麦失败锁定。　[TC-APP-TALK-001](test-cases/TALK.md#tc-app-talk-001)、[TC-APP-TALK-002](test-cases/TALK.md#tc-app-talk-002)、[TC-APP-TALK-003](test-cases/TALK.md#tc-app-talk-003)、[TC-APP-TALK-005](test-cases/TALK.md#tc-app-talk-005)

- [ ] **07** 方向滑切、多指抬起、回中与 K1–K7 双键并按松开与取消，检查 200ms 心跳和续期失败中断。　[TC-APP-CTRL-001](test-cases/CTRL.md#tc-app-ctrl-001)、[TC-APP-CTRL-002](test-cases/CTRL.md#tc-app-ctrl-002)、[TC-APP-CTRL-003](test-cases/CTRL.md#tc-app-ctrl-003)、[TC-APP-CTRL-004](test-cases/CTRL.md#tc-app-ctrl-004)

- [ ] **08** 打开联系人并切筛选，检查选中配色及访客只读。　[TC-APP-CALL-001](test-cases/CALL.md#tc-app-call-001)、[TC-APP-CALL-002](test-cases/CALL.md#tc-app-call-002)

- [ ] **09** 从 AI 对话记录进入详情，两处均有蓝色声明，取消删除保留记录。　[TC-APP-AI-006](test-cases/AI.md#tc-app-ai-006)

- [ ] **10** 全部 AI 识别切换 Pipeline，检查选中态、列表和详情声明及媒体权限。　[TC-APP-REC-003](test-cases/REC.md#tc-app-rec-003)

- [ ] **11** 我的页面核对账号、改密、全部识别记录和协议入口，逐页返回。　[TC-APP-ME-001](test-cases/ME.md#tc-app-me-001)、[TC-APP-ME-002](test-cases/ME.md#tc-app-me-002)

- [ ] **12** 320px、1.6 倍字检查热区和长文本，确认框居中等宽、初焦无蓝框。　[TC-APP-UI-001](test-cases/UI.md#tc-app-ui-001)、[TC-APP-UI-002](test-cases/UI.md#tc-app-ui-002)

- [ ] **13** 解绑确认红，取消不解绑。退出确认绿，取消保留会话，确认清会话。　[TC-APP-AUTH-007](test-cases/AUTH.md#tc-app-auth-007)、[TC-APP-DEV-009](test-cases/DEV.md#tc-app-dev-009)

- [ ] **14** 跑包名版本、祖先和同提交正式 Release 离线门禁，核对同 SHA 两组 CI 和无分发。　[TC-APP-REL-001](test-cases/REL.md#tc-app-rel-001)、[TC-APP-REL-002](test-cases/REL.md#tc-app-rel-002)、[TC-APP-REL-003](test-cases/REL.md#tc-app-rel-003)、[TC-APP-REL-004](test-cases/REL.md#tc-app-rel-004)
