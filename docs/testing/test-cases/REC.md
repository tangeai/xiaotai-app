# REC 用例

[追踪表](../req-coverage.md) · [冒烟清单](../smoke-checklist.md)

### TC-APP-REC-001

**识别配置** · `REQ-REC-01` · L1 · 已自动化

- **前置**　模拟声音、会议和识图方案
- **步骤**　调整顺序，切换方案，提交 8、9 和重复项，再返回版本冲突后载入最新
- **预期**　8 项按序携带版本，超限或重复不提交，冲突锁定编辑，重载后解锁
- 三端红线见[统一标准](../README.md#ui)。筛选选中浅绿绿边，列表与详情顶部均用统一蓝色声明。
- **脚本路径**　[device_services_test.dart](../../../test/features/devices/device_services_test.dart)<br>[map_views_test.dart](../../../test/features/devices/map_views_test.dart)

### TC-APP-REC-002

**访客方案** · `REQ-REC-01` · L1 · 待补齐

- **前置**　Wave 2 权限夹具
- **步骤**　比较主人和访客的公开、私有识图方案，重载冲突配置
- **预期**　按授权展示，冲突不覆盖新配置
- 三端红线见[统一标准](../README.md#ui)。筛选选中浅绿绿边，列表与详情顶部均用统一蓝色声明。
- **脚本路径**　暂无，按步骤核验

### TC-APP-REC-003

**识别列表详情** · `REQ-REC-02` · L0 / L1 · 已自动化

- **前置**　声音、会议、图像记录和分级权限
- **步骤**　切换 Pipeline，进详情，展开逐字稿并翻页，切换图库权限，检查原声和 PDF 入口
- **预期**　筛选参数正确，选中绿底绿边，列表详情蓝色声明，逐字稿按需加载，媒体与导出服从能力
- 三端红线见[统一标准](../README.md#ui)。筛选选中浅绿绿边，列表与详情顶部均用统一蓝色声明。
- **脚本路径**　[activity_palette_test.dart](../../../test/features/devices/activity_palette_test.dart)<br>[map_views_test.dart](../../../test/features/devices/map_views_test.dart)<br>[device_services_test.dart](../../../test/features/devices/device_services_test.dart)<br>[parity_test.dart](../../../test/features/devices/parity_test.dart)<br>[gallery_test.dart](../../../test/features/devices/gallery_test.dart)

### TC-APP-REC-004

**导出内容** · `REQ-REC-02` · L1 · 待补齐

- **前置**　合成复杂图表和可导出会议
- **步骤**　生成 PDF 并与逐字稿、图表逐页比对
- **预期**　分页完整，图表无丢失或裁切
- 三端红线见[统一标准](../README.md#ui)。筛选选中浅绿绿边，列表与详情顶部均用统一蓝色声明。
- **脚本路径**　暂无，按步骤核验
