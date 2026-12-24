import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_empty_view.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/features/agents/ai_resource_controllers.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/plugin_editor.dart';

class DevicePluginsPage extends ConsumerStatefulWidget {
  const DevicePluginsPage({required this.deviceId, super.key});

  final String deviceId;

  @override
  ConsumerState<DevicePluginsPage> createState() => _DevicePluginsPageState();
}

class _DevicePluginsPageState extends ConsumerState<DevicePluginsPage> {
  var _detailGeneration = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(devicePluginsControllerProvider);
    final controller = ref.read(devicePluginsControllerProvider.notifier);
    final plugins = state.plugins;
    final catalogConfirmed = state.catalogConfirmed;

    return Scaffold(
      appBar: AppBar(
        title: const Text('设备插件'),
        actions: <Widget>[
          IconButton(
            tooltip: '新建设备插件',
            onPressed: state.isLoading ? null : () => _edit(controller),
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: '刷新设备插件',
            onPressed: state.isLoading
                ? null
                : () {
                    ++_detailGeneration;
                    controller.load();
                  },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: state.isLoading && plugins == null
                  ? const Center(child: CircularProgressIndicator())
                  : plugins == null
                  ? AppErrorView(
                      message: state.loadError ?? '设备插件加载失败',
                      onRetry: controller.load,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const AppInlineNotice(
                          message: '修改插件会影响引用它的角色，请先核对输入和返回参数。',
                          tone: AppStatusTone.warning,
                        ),
                        if (!catalogConfirmed) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          AppInlineNotice(
                            key: const Key('plugin-stale-catalog-notice'),
                            message: state.isLoading
                                ? '正在刷新设备插件，旧数据仅供参考，暂不可操作'
                                : '${state.loadError ?? '设备插件目录尚未确认'}；旧数据仅供参考，请重试刷新',
                            tone: state.isLoading
                                ? AppStatusTone.info
                                : AppStatusTone.warning,
                          ),
                        ],
                        if (state.detailError case final message?) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          AppInlineNotice(
                            message: message,
                            tone: AppStatusTone.danger,
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Expanded(
                          child: plugins.isEmpty
                              ? const AppEmptyView(
                                  title: '暂无设备插件',
                                  description: '当前账号没有可用的设备插件',
                                  icon: Icons.smart_toy_outlined,
                                )
                              : ListView.separated(
                                  key: const Key('device-plugin-list'),
                                  itemCount: plugins.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(height: AppSpacing.sm),
                                  itemBuilder: (context, index) {
                                    final plugin = plugins[index];
                                    return AppSurface(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        8,
                                        8,
                                        8,
                                      ),
                                      child: ListTile(
                                        key: ValueKey<String>(
                                          'plugin-open-${plugin.id}',
                                        ),
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.smart_toy_outlined,
                                        ),
                                        title: Text(
                                          plugin.name,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                color: AppColors.inkSoft,
                                              ),
                                        ),
                                        subtitle: Text(
                                          '查看说明',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                        trailing: const Icon(
                                          Icons.chevron_right_rounded,
                                        ),
                                        onTap: !catalogConfirmed
                                            ? null
                                            : () => _showDetail(
                                                controller,
                                                plugin,
                                              ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _edit(
    DevicePluginsController controller, [
    DevicePluginDetail? detail,
  ]) async {
    ++_detailGeneration;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PluginEditor(detail: detail)),
    );
    if (mounted && saved == true) await controller.load();
  }

  Future<void> _showDetail(
    DevicePluginsController controller,
    DevicePluginSummary plugin,
  ) async {
    final generation = ++_detailGeneration;
    final detail = await controller.getDetail(plugin.id);
    if (!mounted || generation != _detailGeneration || detail == null) {
      return;
    }
    final edit = await showDialog<bool>(
      context: context,
      builder: (context) => _DevicePluginDetailDialog(detail: detail),
    );
    if (edit == true && mounted) await _edit(controller, detail);
  }
}

class _DevicePluginDetailDialog extends StatelessWidget {
  const _DevicePluginDetailDialog({required this.detail});

  final DevicePluginDetail detail;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(detail.name, style: Theme.of(context).textTheme.titleMedium),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('插件说明'),
                initiallyExpanded: true,
                children: [
                  Text(
                    detail.description.isEmpty ? '暂无描述' : detail.description,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              if (detail.action.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                SelectableText(
                  '动作：${detail.action}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _ParameterSection(title: '输入参数', items: detail.inputParams),
              const SizedBox(height: AppSpacing.md),
              _ParameterSection(title: '返回参数', items: detail.returnParams),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('编辑设备插件'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _ParameterSection extends StatelessWidget {
  const _ParameterSection({required this.title, required this.items});

  final String title;
  final List<DevicePluginParameter> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: AppColors.inkSoft),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (items.isEmpty)
          Text('无', style: Theme.of(context).textTheme.bodySmall)
        else
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: AppSurface(
                padding: const EdgeInsets.all(AppSpacing.sm),
                color: AppColors.surfaceMuted,
                shadow: null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${item.name.isEmpty ? '未命名' : item.name} · '
                      '${item.type.isEmpty ? '未知类型' : item.type}'
                      '${item.required ? ' · 必填' : ''}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.inkSoft,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.description.isNotEmpty)
                      Text(
                        item.description,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (item.defaultValue != null)
                      Text(
                        '默认值：${item.defaultValue}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (item.enumValues.isNotEmpty)
                      Text(
                        '可选值：${item.enumValues.join('、')}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
