import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_empty_view.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/agents/agent_form_components.dart';
import 'package:thingconnect/features/agents/ai_resource_controllers.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';

class McpToolsPage extends ConsumerStatefulWidget {
  const McpToolsPage({required this.deviceId, super.key});

  final String deviceId;

  @override
  ConsumerState<McpToolsPage> createState() => _McpToolsPageState();
}

class _McpToolsPageState extends ConsumerState<McpToolsPage> {
  var _detailGeneration = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mcpToolsControllerProvider);
    final controller = ref.read(mcpToolsControllerProvider.notifier);
    final tools = state.tools;
    final catalogConfirmed = state.catalogConfirmed;

    return Scaffold(
      appBar: AppBar(
        title: const Text('MCP 工具'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新 MCP 工具',
            onPressed: state.isLoading ? null : () => _refresh(controller),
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
              child: state.isLoading && tools == null
                  ? const Center(child: CircularProgressIndicator())
                  : tools == null
                  ? AppErrorView(
                      message: state.loadError ?? 'MCP 工具加载失败',
                      onRetry: controller.load,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const AppInlineNotice(
                          message:
                              '全局工具由平台维护，只能查看。编辑带 Bearer 鉴权的工具时，必须重新输入 token，客户端不会回显或缓存旧值。',
                          tone: AppStatusTone.info,
                        ),
                        if (!catalogConfirmed) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          AppInlineNotice(
                            key: const Key('mcp-stale-catalog-notice'),
                            message: state.isLoading
                                ? '正在刷新 MCP 工具，旧数据仅供参考，暂不可操作'
                                : '${state.loadError ?? 'MCP 工具目录尚未确认'}；旧数据仅供参考，请重试刷新',
                            tone: state.isLoading
                                ? AppStatusTone.info
                                : AppStatusTone.warning,
                          ),
                        ],
                        if (state.actionError case final message?) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          AppInlineNotice(
                            message: message,
                            tone: AppStatusTone.danger,
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        Expanded(
                          child: tools.isEmpty
                              ? const AppEmptyView(
                                  title: '暂无 MCP 工具',
                                  description: '可创建当前应用自己的 MCP 工具',
                                  icon: Icons.extension_outlined,
                                )
                              : ListView.separated(
                                  key: const Key('mcp-tool-list'),
                                  itemCount: tools.length,
                                  separatorBuilder: (context, index) =>
                                      const SizedBox(height: AppSpacing.sm),
                                  itemBuilder: (context, index) {
                                    final tool = tools[index];
                                    return _McpToolCard(
                                      tool: tool,
                                      busy:
                                          state.isMutating || !catalogConfirmed,
                                      onOpen: () => _openTool(controller, tool),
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
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('mcp-add-action'),
        onPressed:
            state.isMutating || !catalogConfirmed || state.creationQuotaReached
            ? null
            : () => _openCreate(context, controller),
        icon: const Icon(Icons.add_rounded),
        label: Text(state.creationQuotaReached ? '额度已用尽' : '新建工具'),
      ),
    );
  }

  Future<void> _refresh(McpToolsController controller) async {
    ++_detailGeneration;
    controller.cancelDetailIntent();
    await controller.load();
  }

  Future<void> _openCreate(
    BuildContext context,
    McpToolsController controller,
  ) async {
    ++_detailGeneration;
    controller.cancelDetailIntent();
    await _openEditor(context, controller);
  }

  Future<void> _openTool(
    McpToolsController controller,
    McpToolSummary tool,
  ) async {
    final generation = ++_detailGeneration;
    final detail = await controller.getForEditing(
      tool.id,
      global: tool.source == McpToolSource.global,
    );
    if (!mounted || generation != _detailGeneration || detail == null) {
      return;
    }
    if (tool.source == McpToolSource.global || !detail.isWritable) {
      await showDialog<void>(
        context: context,
        builder: (context) => _McpDetailDialog(detail: detail),
      );
      return;
    }
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('管理工具')),
            for (final label in ['编辑工具', '删除工具', '取消'])
              ListTile(
                title: Text(label),
                onTap: () => Navigator.pop(context, label),
              ),
          ],
        ),
      ),
    );
    if (!mounted || generation != _detailGeneration) return;
    if (action == '编辑工具') {
      await _openEditor(context, controller, detail: detail);
      return;
    }
    if (action == '删除工具' &&
        await showAppConfirmDialog(
          context,
          title: '删除 MCP 工具？',
          message: '该工具将不再可用于智能体配置。',
          confirmLabel: '删除',
          destructive: true,
        ) &&
        mounted &&
        generation == _detailGeneration) {
      final ok = await controller.delete(detail.id);
      if (mounted) {
        AppSnackbar.showMessage(
          context,
          ok ? 'MCP 工具已删除' : controller.actionError ?? '删除失败，请刷新后重试',
        );
      }
    }
  }

  Future<void> _openEditor(
    BuildContext context,
    McpToolsController controller, {
    McpToolDetail? detail,
  }) async {
    final result = await showDialog<_McpEditorResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _McpEditorDialog(
        detail: detail,
        onSave: (input) async {
          final succeeded = detail == null
              ? await controller.create(input)
              : await controller.update(detail.id, input);
          return (
            succeeded: succeeded,
            error: controller.actionError,
            businessCode: controller.actionBusinessCode,
          );
        },
        onDelete: detail == null
            ? null
            : () async {
                final succeeded = await controller.delete(detail.id);
                return (
                  succeeded: succeeded,
                  error: controller.actionError,
                  businessCode: controller.actionBusinessCode,
                );
              },
      ),
    );
    if (context.mounted && result != null) {
      AppSnackbar.showMessage(
        context,
        result == _McpEditorResult.stale
            ? 'MCP 工具已不可编辑，目录已刷新'
            : result == _McpEditorResult.deleted
            ? 'MCP 工具已删除'
            : detail == null
            ? 'MCP 工具已创建'
            : 'MCP 工具已保存',
      );
    }
  }
}

class _McpToolCard extends StatelessWidget {
  const _McpToolCard({
    required this.tool,
    required this.busy,
    required this.onOpen,
  });

  final McpToolSummary tool;
  final bool busy;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final global = tool.source == McpToolSource.global;
    return AppSurface(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: <Widget>[
          Icon(global ? Icons.public_rounded : Icons.extension_outlined),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  tool.name,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: AppColors.inkSoft),
                ),
                Text(
                  global ? '平台全局 · 只读' : '应用级 · 打开后核对所有权',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey<String>('mcp-open-${tool.id}'),
            tooltip: global ? '查看' : '查看/管理',
            onPressed: busy ? null : onOpen,
            icon: Icon(
              global ? Icons.visibility_outlined : Icons.edit_outlined,
            ),
          ),
        ],
      ),
    );
  }
}

class _McpDetailDialog extends StatelessWidget {
  const _McpDetailDialog({required this.detail});

  final McpToolDetail detail;

  @override
  Widget build(BuildContext context) {
    final config = detail.config ?? const <String, Object?>{};
    return AlertDialog(
      title: Text(detail.name, style: Theme.of(context).textTheme.titleMedium),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              detail.description.isEmpty ? '暂无描述' : detail.description,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            SelectableText('工具 ID · ${detail.id}'),
            SelectableText(
              '地址：${config['url'] ?? '未提供'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '传输：${config['type'] ?? '未提供'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              detail.enabled ? '状态：已启用' : '状态：已停用',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _McpEditorDialog extends StatefulWidget {
  const _McpEditorDialog({required this.onSave, this.onDelete, this.detail});

  final McpToolDetail? detail;
  final Future<({bool succeeded, String? error, int? businessCode})> Function(
    McpToolInput input,
  )
  onSave;
  final Future<({bool succeeded, String? error, int? businessCode})> Function()?
  onDelete;

  @override
  State<_McpEditorDialog> createState() => _McpEditorDialogState();
}

class _McpEditorDialogState extends State<_McpEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _urlController;
  late final TextEditingController _tokenController;
  late McpTransportType _transportType;
  late bool _enabled;
  late bool _usesBearer;
  late final bool _requiresFreshBearer;
  var _saving = false;
  var _submissionBlocked = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final config = widget.detail?.config ?? const <String, Object?>{};
    final authentication = config['authentication'];
    final authenticationMap = authentication is Map
        ? Map<Object?, Object?>.from(authentication)
        : const <Object?, Object?>{};
    _requiresFreshBearer =
        authenticationMap['type']?.toString() == 'BearerToken';
    _usesBearer = _requiresFreshBearer;
    _nameController = TextEditingController(text: widget.detail?.name ?? '');
    _descriptionController = TextEditingController(
      text: widget.detail?.description ?? '',
    );
    _urlController = TextEditingController(
      text: config['url']?.toString() ?? '',
    );
    _tokenController = TextEditingController();
    _transportType = config['type']?.toString() == 'sse'
        ? McpTransportType.sse
        : McpTransportType.streamableHttp;
    _enabled = widget.detail?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.detail == null ? '新建 MCP 工具' : '编辑 MCP 工具',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                key: const Key('mcp-name-field'),
                controller: _nameController,
                style: AgentFormTextStyles.input(context),
                decoration: const InputDecoration(labelText: '名称 *'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                key: const Key('mcp-url-field'),
                controller: _urlController,
                style: AgentFormTextStyles.input(context),
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: '绝对 URL *'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _descriptionController,
                style: AgentFormTextStyles.input(context),
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: '描述'),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<McpTransportType>(
                initialValue: _transportType,
                style: AgentFormTextStyles.input(context),
                decoration: const InputDecoration(labelText: '传输类型'),
                items: const <DropdownMenuItem<McpTransportType>>[
                  DropdownMenuItem(
                    value: McpTransportType.streamableHttp,
                    child: Text('Streamable HTTP'),
                  ),
                  DropdownMenuItem(
                    value: McpTransportType.sse,
                    child: Text('SSE'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(
                        () => _transportType = value ?? _transportType,
                      ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Bearer Token 鉴权',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppColors.inkSoft),
                ),
                subtitle: _requiresFreshBearer
                    ? Text(
                        '继续使用需重新输入 token；也可以关闭鉴权',
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    : null,
                value: _usesBearer,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _usesBearer = value),
              ),
              if (_usesBearer)
                TextField(
                  key: const Key('mcp-token-field'),
                  controller: _tokenController,
                  style: AgentFormTextStyles.input(context),
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Bearer Token *',
                  ),
                ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '启用',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppColors.inkSoft),
                ),
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _enabled = value),
              ),
              if (_error case final message?)
                AppInlineNotice(message: message, tone: AppStatusTone.danger),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        if (widget.onDelete != null)
          TextButton(
            key: const Key('mcp-delete-action'),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: _saving ? null : _delete,
            child: const Text('删除'),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('mcp-save-action'),
          onPressed: _saving || _submissionBlocked ? null : _save,
          child: _saving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存'),
        ),
      ],
    );
  }

  Future<void> _save() async {
    final token = _tokenController.text.trim();
    if (_usesBearer && token.isEmpty) {
      setState(() => _error = '请输入新的 Bearer Token');
      return;
    }
    late final McpToolInput input;
    try {
      input = McpToolInput(
        name: _nameController.text,
        url: _urlController.text,
        description: _descriptionController.text,
        transportType: _transportType,
        enabled: _enabled,
        bearerToken: _usesBearer ? token : null,
      );
    } on FormatException {
      setState(() => _error = '请填写名称和有效的绝对 URL');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.onSave(input);
    if (!mounted) {
      return;
    }
    if (result.succeeded) {
      Navigator.pop(context, _McpEditorResult.saved);
      return;
    }
    if (result.businessCode == 40300 || result.businessCode == 40400) {
      Navigator.pop(context, _McpEditorResult.stale);
      return;
    }
    setState(() {
      _saving = false;
      _submissionBlocked = result.businessCode == 42900;
      _error = result.error ?? '保存失败，请检查输入后重试';
    });
  }

  Future<void> _delete() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除 MCP 工具？',
      message: '该工具将不再可用于智能体配置。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.onDelete!();
    if (!mounted) return;
    if (result.succeeded) {
      Navigator.pop(context, _McpEditorResult.deleted);
      return;
    }
    if (result.businessCode == 40300 || result.businessCode == 40400) {
      Navigator.pop(context, _McpEditorResult.stale);
      return;
    }
    setState(() {
      _saving = false;
      _error = result.error ?? '删除失败，请返回列表刷新后重试';
    });
  }
}

enum _McpEditorResult { saved, deleted, stale }
