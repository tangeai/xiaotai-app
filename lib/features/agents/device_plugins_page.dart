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
    final edit = await showModalBottomSheet<bool>(
      useSafeArea: true,
      isScrollControlled: true,
      context: context,
      builder: (context) => _DevicePluginDetailSheet(detail: detail),
    );
    if (edit == true && mounted) await _edit(controller, detail);
  }
}

class _DevicePluginDetailSheet extends StatelessWidget {
  const _DevicePluginDetailSheet({required this.detail});

  final DevicePluginDetail detail;

  @override
  Widget build(BuildContext context) {
    final summary = detail.description.length > 120
        ? RegExp(
            r'^.+?(?:[。！？]|[.!?](?=\s))(?=.)',
            dotAll: true,
          ).stringMatch(detail.description)
        : null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    detail.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (detail.action.isNotEmpty) SelectableText('动作：${detail.action}'),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (summary == null)
                      SelectableText(
                        detail.description.isEmpty
                            ? '暂无描述'
                            : detail.description,
                      )
                    else
                      ExpansionTile(
                        title: Text(summary),
                        children: [
                          SelectableText(
                            detail.description.substring(summary.length),
                          ),
                        ],
                      ),
                    const SizedBox(height: AppSpacing.md),
                    _ParameterSection(title: '输入参数', items: detail.inputParams),
                    const SizedBox(height: AppSpacing.md),
                    _ParameterSection(
                      title: '返回字段',
                      items: detail.returnParams,
                    ),
                  ],
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('编辑设备插件'),
            ),
          ],
        ),
      ),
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
          Text(title == '输入参数' ? '无需输入参数' : '无返回字段')
        else
          Table(
            border: TableBorder.all(color: AppColors.line),
            columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(3)},
            children: [
              TableRow(
                decoration: const BoxDecoration(color: AppColors.surfaceMuted),
                children: [
                  for (final t in [title == '输入参数' ? '参数' : '字段', '说明'])
                    Padding(padding: const EdgeInsets.all(8), child: Text(t)),
                ],
              ),
              for (final item in items)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: SelectableText(
                        '${item.name.isEmpty ? '—' : item.name}\n${item.type} · ${item.required ? '必填' : '选填'}',
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: SelectableText(
                        [
                          item.description.isEmpty ? '—' : item.description,
                          if (item.defaultValue != null)
                            '默认值：${item.defaultValue}',
                          if (item.enumValues.isNotEmpty)
                            '可选值：${item.enumValues.join('、')}',
                        ].join('\n'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}
