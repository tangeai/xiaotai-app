# AI 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-AI-001

**角色与试听** · `REQ-AI-01` · L1 · 已自动化

- **前置**　预设和自建角色、模拟播放器
- **步骤**　访问只读预设，新建保存绑定并删除自建角色，切换试听，测试语速语调上下界，访客查看
- **预期**　预设只读，写后刷新，试听切换停旧音，范围 0.5–2，访客显示当前名且无新建
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　[agent_workspace_page_test.dart](../../../test/features/agents/agent_workspace_page_test.dart)<br>[agent_models_test.dart](../../../test/features/agents/agent_models_test.dart)<br>[agent_controllers_test.dart](../../../test/features/agents/agent_controllers_test.dart)<br>[widget_test.dart](../../../test/widget_test.dart)

### TC-APP-AI-002

**导入校验** · `REQ-AI-01` · L1 · 已自动化

- **前置**　版本化角色 JSON 含失效资源
- **步骤**　预览、移除失效资源后保存副本，传非法字段路径
- **预期**　须明确处理再保存，非法路径拒绝
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　[parity_test.dart](../../../test/features/devices/parity_test.dart)

### TC-APP-AI-003

**导出回读** · `REQ-AI-01` · L1 · 待补齐

- **前置**　自建角色含合成配置
- **步骤**　导出、导入为副本，比对字段及原角色
- **预期**　格式有效、敏感值不泄漏、原角色不被覆盖
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　暂无，按步骤核验

### TC-APP-AI-004

**资源管理** · `REQ-AI-02` · L1 · 已自动化

- **前置**　模拟知识库、MCP 和设备插件
- **步骤**　上传关联失败后重试，模拟额度和陈旧响应，打开插件详情
- **预期**　可恢复草稿，超额锁定，过期数据只读，插件只读，MCP 不回填敏感字段
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　[ai_resource_pages_test.dart](../../../test/features/agents/ai_resource_pages_test.dart)<br>[ai_resource_controllers_test.dart](../../../test/features/agents/ai_resource_controllers_test.dart)<br>[ai_resource_models_test.dart](../../../test/features/agents/ai_resource_models_test.dart)

### TC-APP-AI-005

**跨端写入合同** · `REQ-AI-02` · L1 · 待补齐

- **前置**　架构确认可写资源范围后提供隔离夹具
- **步骤**　分别以可写和只读身份更新资源并回读
- **预期**　写入和拒绝符合约定，错误反馈一致
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　暂无，按步骤核验

### TC-APP-AI-006

**对话记录** · `REQ-AI-03` · L0 / L1 · 已自动化

- **前置**　模拟分页和详情
- **步骤**　翻页返回，进入详情，取消删除，核验删除请求引用及两处声明
- **预期**　取消无删除，删除使用引用头，列表详情均渲染蓝色声明
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　[map_views_test.dart](../../../test/features/devices/map_views_test.dart)<br>[device_services_test.dart](../../../test/features/devices/device_services_test.dart)<br>[activity_palette_test.dart](../../../test/features/devices/activity_palette_test.dart)

### TC-APP-AI-007

**确认删除** · `REQ-AI-03` · L1 · 待补齐

- **前置**　两页模拟会话
- **步骤**　末页删除最后一项，模拟失败再成功
- **预期**　失败保留，成功后刷新到有效页
- 三端红线见[统一标准](../README.md#ui)。当前角色浅绿，对话列表与详情顶部均用统一蓝色声明。
- **脚本路径**　暂无，按步骤核验
