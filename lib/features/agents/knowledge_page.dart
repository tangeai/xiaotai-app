import 'package:file_picker/file_picker.dart';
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

class KnowledgePage extends ConsumerWidget {
  const KnowledgePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(knowledgeControllerProvider);
    final controller = ref.read(knowledgeControllerProvider.notifier);
    final catalogConfirmed = state.indexesConfirmed;
    final selected = state.indexes?.cast<KnowledgeIndex?>().firstWhere(
      (index) => index?.id == state.selectedIndexId,
      orElse: () => null,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('知识库与文件'),
        actions: <Widget>[
          if (selected != null)
            TextButton(
              key: const Key('knowledge-use-action'),
              onPressed: state.isBusy || !catalogConfirmed
                  ? null
                  : () {
                      if (controller.canUseIndex(selected.id)) {
                        Navigator.of(context).pop(selected.id);
                      }
                    },
              child: const Text('使用此知识库'),
            ),
          IconButton(
            tooltip: '新建知识库',
            onPressed:
                state.isBusy ||
                    !catalogConfirmed ||
                    state.indexCreationQuotaReached ||
                    state.pendingCreatedIndexId != null
                ? null
                : () => _createIndex(context, controller),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: state.isLoadingIndexes && state.indexes == null
            ? const Center(child: CircularProgressIndicator())
            : state.indexes == null
            ? AppErrorView(
                message: state.indexesError ?? '知识库加载失败',
                onRetry: controller.loadIndexes,
              )
            : RefreshIndicator(
                onRefresh: controller.loadIndexes,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
                  children: <Widget>[
                    AppPageHeader(
                      title: '知识库',
                      count: state.indexes!.length,
                      subtitle: '上传文件后，关联到知识库即可供角色使用',
                      titleStyle: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 18, color: AppColors.ink),
                      subtitleStyle: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.subtle),
                    ),
                    if (!catalogConfirmed) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      AppInlineNotice(
                        key: const Key('knowledge-stale-catalog-notice'),
                        message: state.isLoadingIndexes
                            ? '正在刷新知识库目录，旧数据仅供参考，暂不可操作'
                            : '${state.indexesError ?? '知识库目录尚未确认'}；旧数据仅供参考，请重试刷新',
                        tone: state.isLoadingIndexes
                            ? AppStatusTone.info
                            : AppStatusTone.warning,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    if (state.indexes!.length > 1)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final index in state.indexes!)
                            ChoiceChip(
                              label: Text(index.name),
                              selected: index.id == state.selectedIndexId,
                              onSelected: state.isBusy || !catalogConfirmed
                                  ? null
                                  : (value) {
                                      if (value) {
                                        controller.selectIndex(index.id);
                                      }
                                    },
                            ),
                        ],
                      ),
                    if (state.indexes!.isEmpty)
                      AppEmptyView(
                        title: '还没有知识库',
                        description: '先创建知识库，再上传并关联文件',
                        icon: Icons.library_books_outlined,
                        action: FilledButton.icon(
                          onPressed:
                              state.isBusy ||
                                  !catalogConfirmed ||
                                  state.indexCreationQuotaReached ||
                                  state.pendingCreatedIndexId != null
                              ? null
                              : () => _createIndex(context, controller),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('新建知识库'),
                        ),
                      )
                    else ...<Widget>[
                      DropdownButtonFormField<String>(
                        key: ValueKey<String>(
                          'knowledge-select-${state.selectedIndexId}',
                        ),
                        isExpanded: true,
                        initialValue: state.selectedIndexId,
                        decoration: const InputDecoration(labelText: '当前知识库'),
                        items: state.indexes!
                            .map(
                              (index) => DropdownMenuItem(
                                value: index.id,
                                child: Text(index.name),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: state.isBusy || !catalogConfirmed
                            ? null
                            : (value) {
                                if (value != null) {
                                  controller.selectIndex(value);
                                }
                              },
                      ),
                      if (selected != null &&
                          selected.description.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(selected.description),
                        ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (selected?.isDefault == true)
                            const AppStatusBadge(
                              label: '平台默认 · 只读',
                              tone: AppStatusTone.warning,
                              fontSize: 12,
                            ),
                          OutlinedButton.icon(
                            onPressed:
                                selected == null ||
                                    selected.isDefault ||
                                    !catalogConfirmed ||
                                    state.isBusy
                                ? null
                                : () =>
                                      _editIndex(context, controller, selected),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('编辑'),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            onPressed:
                                selected == null ||
                                    selected.isDefault ||
                                    !catalogConfirmed ||
                                    state.isBusy
                                ? null
                                : () => _deleteIndex(
                                    context,
                                    controller,
                                    selected,
                                  ),
                            icon: const Icon(Icons.delete_outline_rounded),
                            label: const Text('删除'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AgentKnowledgeUploadCard(
                        state: state,
                        controller: controller,
                        readOnly:
                            !catalogConfirmed || (selected?.isDefault ?? false),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AppSectionHeader(
                        title: '已关联文件',
                        count: state.documents?.length,
                        titleStyle: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: AppColors.inkSoft),
                        trailing: IconButton(
                          tooltip: '刷新文件',
                          onPressed:
                              state.isLoadingDocuments ||
                                  state.isBusy ||
                                  !catalogConfirmed
                              ? null
                              : controller.loadDocuments,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (!state.documentsConfirmed && state.documents != null)
                        AppInlineNotice(
                          key: const Key('knowledge-stale-documents-notice'),
                          message: state.isLoadingDocuments
                              ? '正在刷新已关联文件，旧数据仅供参考，暂不可操作'
                              : '${state.documentsError ?? '关联文件目录尚未确认'}；旧数据仅供参考，请重试刷新',
                          tone: state.isLoadingDocuments
                              ? AppStatusTone.info
                              : AppStatusTone.warning,
                        ),
                      if (state.isLoadingDocuments && state.documents == null)
                        const Center(child: CircularProgressIndicator())
                      else if (state.documents == null &&
                          state.documentsError != null)
                        AppInlineNotice(
                          message: state.documentsError!,
                          tone: AppStatusTone.warning,
                        )
                      else if (state.documents?.isEmpty ?? true)
                        const AppEmptyView(
                          title: '暂无关联文件',
                          icon: Icons.description_outlined,
                        )
                      else
                        ...state.documents!.map(
                          (document) => Card(
                            child: ListTile(
                              leading: const Icon(Icons.description_outlined),
                              title: Text(
                                document.name,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(color: AppColors.inkSoft),
                              ),
                              subtitle: Text(
                                _formatBytes(document.size),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              trailing: selected?.isDefault == true
                                  ? const AppStatusBadge(
                                      label: '只读',
                                      tone: AppStatusTone.warning,
                                      fontSize: 12,
                                    )
                                  : PopupMenuButton<String>(
                                      key: ValueKey<String>(
                                        'knowledge-document-actions-${document.documentId}',
                                      ),
                                      enabled:
                                          catalogConfirmed &&
                                          state.documentsConfirmed &&
                                          state.filesConfirmed &&
                                          !state.isBusy,
                                      onSelected: (action) async {
                                        if (action == 'remove') {
                                          final ok = await controller
                                              .removeDocument(
                                                document.documentId,
                                              );
                                          if (context.mounted && ok) {
                                            AppSnackbar.showMessage(
                                              context,
                                              '已从知识库移除',
                                            );
                                          }
                                        } else if (action == 'delete') {
                                          final confirmed =
                                              await showAppConfirmDialog(
                                                context,
                                                title: '删除文件？',
                                                message:
                                                    '该操作会删除本人文件，不只是解除知识库关联。',
                                                confirmLabel: '删除',
                                                destructive: true,
                                              );
                                          if (!confirmed) return;
                                          final ok = await controller
                                              .deleteFile(document.documentId);
                                          if (context.mounted && ok) {
                                            AppSnackbar.showMessage(
                                              context,
                                              '文件已删除',
                                            );
                                          }
                                        }
                                      },
                                      itemBuilder: (context) =>
                                          const <PopupMenuEntry<String>>[
                                            PopupMenuItem(
                                              value: 'remove',
                                              child: Text('仅解除关联'),
                                            ),
                                            PopupMenuItem(
                                              value: 'delete',
                                              child: Text('删除本人文件'),
                                            ),
                                          ],
                                    ),
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.lg),
                      AppSectionHeader(
                        title: '本人上传文件',
                        count: state.files?.length,
                        titleStyle: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: AppColors.inkSoft),
                        trailing: IconButton(
                          tooltip: '刷新文件清单',
                          onPressed: state.isLoadingFiles || state.isBusy
                              ? null
                              : controller.loadFiles,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (!state.filesConfirmed && state.files != null)
                        AppInlineNotice(
                          key: const Key('knowledge-stale-files-notice'),
                          message: state.isLoadingFiles
                              ? '正在刷新本人文件，旧数据仅供参考，暂不可操作'
                              : '${state.filesError ?? '本人文件目录尚未确认'}；旧数据仅供参考，请重试刷新',
                          tone: state.isLoadingFiles
                              ? AppStatusTone.info
                              : AppStatusTone.warning,
                        ),
                      if (state.isLoadingFiles && state.files == null)
                        const Center(child: CircularProgressIndicator())
                      else if (state.files == null && state.filesError != null)
                        AppInlineNotice(
                          message: state.filesError!,
                          tone: AppStatusTone.warning,
                        )
                      else if (state.files?.isEmpty ?? true)
                        const AppEmptyView(
                          title: '暂无本人上传文件',
                          description: '已上传但关联失败的文件会保留在这里，可重新关联或删除',
                          icon: Icons.folder_copy_outlined,
                        )
                      else
                        ...state.files!.map((file) {
                          final isAssociated =
                              state.documents?.any(
                                (item) => item.documentId == file.documentId,
                              ) ??
                              false;
                          return Card(
                            child: ListTile(
                              leading: const Icon(Icons.insert_drive_file),
                              title: Text(
                                file.name,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(color: AppColors.inkSoft),
                              ),
                              subtitle: Text(
                                isAssociated
                                    ? '已关联当前知识库 · ${_formatBytes(file.size)}'
                                    : _formatBytes(file.size),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              trailing: PopupMenuButton<String>(
                                key: ValueKey<String>(
                                  'knowledge-file-actions-${file.documentId}',
                                ),
                                enabled:
                                    catalogConfirmed &&
                                    state.documentsConfirmed &&
                                    state.filesConfirmed &&
                                    !state.isBusy,
                                onSelected: (action) async {
                                  if (action == 'associate') {
                                    final ok = await controller.associateFile(
                                      file.documentId,
                                    );
                                    if (context.mounted && ok) {
                                      AppSnackbar.showMessage(context, '文件已关联');
                                    }
                                    return;
                                  }
                                  final confirmed = await showAppConfirmDialog(
                                    context,
                                    title: '删除文件？',
                                    message: '该操作会删除本人上传文件。',
                                    confirmLabel: '删除',
                                    destructive: true,
                                  );
                                  if (!confirmed) return;
                                  final ok = await controller.deleteFile(
                                    file.documentId,
                                  );
                                  if (context.mounted && ok) {
                                    AppSnackbar.showMessage(context, '文件已删除');
                                  }
                                },
                                itemBuilder: (context) =>
                                    <PopupMenuEntry<String>>[
                                      if (!isAssociated &&
                                          selected?.isDefault != true)
                                        const PopupMenuItem(
                                          value: 'associate',
                                          child: Text('关联当前知识库'),
                                        ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('删除本人文件'),
                                      ),
                                    ],
                              ),
                            ),
                          );
                        }),
                    ],
                    if (state.actionError case final message?) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      AppInlineNotice(
                        message: message,
                        tone: AppStatusTone.danger,
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _createIndex(
    BuildContext context,
    KnowledgeController controller,
  ) async {
    final result = await showDialog<_KnowledgeIndexDialogResult>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _KnowledgeIndexDialog(
        title: '新建知识库',
        onSave: (name, description) async {
          final creation = await controller.createIndex(
            name: name,
            description: description,
          );
          return (
            succeeded:
                creation.status == KnowledgeIndexCreationStatus.confirmed,
            submittedUnconfirmed:
                creation.status ==
                KnowledgeIndexCreationStatus.submittedUnconfirmed,
            error: controller.actionError,
            businessCode: controller.actionBusinessCode,
          );
        },
      ),
    );
    if (!context.mounted || result == null) return;
    if (result == _KnowledgeIndexDialogResult.saved) {
      AppSnackbar.showMessage(context, '知识库已创建');
    } else if (result == _KnowledgeIndexDialogResult.submittedUnconfirmed) {
      AppSnackbar.showError(context, '知识库已提交创建，目录尚未确认，请刷新后再使用');
    } else {
      AppSnackbar.showError(context, '知识库状态已变化，目录已刷新');
    }
  }

  Future<void> _editIndex(
    BuildContext context,
    KnowledgeController controller,
    KnowledgeIndex index,
  ) async {
    final result = await showDialog<_KnowledgeIndexDialogResult>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _KnowledgeIndexDialog(
        title: '编辑知识库',
        initialName: index.name,
        initialDescription: index.description,
        onSave: (name, description) async {
          final ok = await controller.updateIndex(
            index.id,
            name: name,
            description: description,
          );
          return (
            succeeded: ok,
            submittedUnconfirmed: false,
            error: controller.actionError,
            businessCode: controller.actionBusinessCode,
          );
        },
      ),
    );
    if (!context.mounted || result == null) return;
    if (result == _KnowledgeIndexDialogResult.saved) {
      AppSnackbar.showMessage(context, '知识库已更新');
    } else {
      AppSnackbar.showError(context, '知识库已不可编辑，目录已刷新');
    }
  }

  Future<void> _deleteIndex(
    BuildContext context,
    KnowledgeController controller,
    KnowledgeIndex index,
  ) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除知识库？',
      message: '已选择该知识库的角色会失去检索能力。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    final ok = await controller.deleteIndex(index.id);
    if (context.mounted && ok) {
      AppSnackbar.showMessage(context, '知识库已删除');
    } else if (context.mounted &&
        (controller.actionBusinessCode == 40300 ||
            controller.actionBusinessCode == 40400)) {
      AppSnackbar.showError(context, '知识库已不可用，目录已刷新');
    }
  }
}

class AgentKnowledgeUploadCard extends StatelessWidget {
  const AgentKnowledgeUploadCard({
    required this.state,
    required this.controller,
    required this.readOnly,
    super.key,
  });

  final KnowledgeState state;
  final KnowledgeController controller;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final upload = state.upload;
    final status = switch (upload.phase) {
      KnowledgeUploadPhase.idle => null,
      KnowledgeUploadPhase.uploading =>
        '正在上传 ${(upload.progress * 100).round()}%',
      KnowledgeUploadPhase.associating => '文件已上传，正在关联知识库',
      KnowledgeUploadPhase.cancelled =>
        state.operationInFlight ? '正在取消并核对服务端状态…' : '操作已取消',
      KnowledgeUploadPhase.uploadFailed => upload.error ?? '上传失败',
      KnowledgeUploadPhase.uploadedButAssociationFailed =>
        upload.error ?? '文件已上传，但关联知识库失败',
      KnowledgeUploadPhase.complete => '文件已上传并关联',
    };
    return AppSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppSectionHeader(
            title: '上传文件',
            description: '支持 txt、pdf、doc、docx、md、json；大小限制以服务端为准',
            titleStyle: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: AppColors.inkSoft),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (upload.isActive) ...<Widget>[
            LinearProgressIndicator(
              value: upload.phase == KnowledgeUploadPhase.associating
                  ? null
                  : upload.progress == 0
                  ? null
                  : upload.progress,
            ),
            const SizedBox(height: AppSpacing.xs),
            OutlinedButton.icon(
              onPressed: controller.cancelUpload,
              icon: const Icon(Icons.close_rounded),
              label: Text(
                upload.phase == KnowledgeUploadPhase.associating
                    ? '取消关联'
                    : '取消上传',
              ),
            ),
          ] else
            FilledButton.icon(
              key: const Key('knowledge-upload-action'),
              onPressed:
                  state.selectedIndexId == null || readOnly || state.isBusy
                  ? null
                  : () async {
                      final result = await FilePicker.platform.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: const <String>[
                          'txt',
                          'pdf',
                          'doc',
                          'docx',
                          'md',
                          'json',
                        ],
                      );
                      final path = result?.files.single.path;
                      if (path == null) return;
                      final ok = await controller.uploadFile(path);
                      if (context.mounted && ok) {
                        AppSnackbar.showMessage(context, '文件已上传并关联');
                      }
                    },
              icon: const Icon(Icons.upload_file_outlined),
              label: const Text('选择并上传'),
            ),
          if (status != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            AppInlineNotice(
              message: status,
              tone: upload.phase == KnowledgeUploadPhase.complete
                  ? AppStatusTone.success
                  : upload.phase == KnowledgeUploadPhase.cancelled
                  ? AppStatusTone.neutral
                  : upload.isActive
                  ? AppStatusTone.info
                  : AppStatusTone.warning,
              action:
                  upload.phase ==
                      KnowledgeUploadPhase.uploadedButAssociationFailed
                  ? TextButton(
                      onPressed: state.isBusy || !state.indexesConfirmed
                          ? null
                          : controller.retryAssociation,
                      child: const Text('重试关联'),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _KnowledgeIndexDialog extends StatefulWidget {
  const _KnowledgeIndexDialog({
    required this.title,
    required this.onSave,
    this.initialName = '',
    this.initialDescription = '',
  });

  final String title;
  final String initialName;
  final String initialDescription;
  final Future<
    ({
      bool succeeded,
      bool submittedUnconfirmed,
      String? error,
      int? businessCode,
    })
  >
  Function(String name, String description)
  onSave;

  @override
  State<_KnowledgeIndexDialog> createState() => _KnowledgeIndexDialogState();
}

class _KnowledgeIndexDialogState extends State<_KnowledgeIndexDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  var _saving = false;
  var _submissionBlocked = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _descriptionController = TextEditingController(
      text: widget.initialDescription,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            key: const Key('knowledge-index-name-field'),
            controller: _nameController,
            style: AgentFormTextStyles.input(context),
            decoration: const InputDecoration(labelText: '名称 *'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _descriptionController,
            style: AgentFormTextStyles.input(context),
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: '描述'),
          ),
          if (_error case final message?) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            AppInlineNotice(message: message, tone: AppStatusTone.danger),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('knowledge-index-save-action'),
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
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.onSave(
      _nameController.text,
      _descriptionController.text,
    );
    if (!mounted) return;
    if (result.succeeded) {
      Navigator.of(context).pop(_KnowledgeIndexDialogResult.saved);
      return;
    }
    if (result.submittedUnconfirmed) {
      Navigator.of(
        context,
      ).pop(_KnowledgeIndexDialogResult.submittedUnconfirmed);
      return;
    }
    if (result.businessCode == 40300 || result.businessCode == 40400) {
      Navigator.of(context).pop(_KnowledgeIndexDialogResult.stale);
      return;
    }
    setState(() {
      _saving = false;
      _submissionBlocked = result.businessCode == 42900;
      _error = result.error ?? '保存失败，请检查输入后重试';
    });
  }
}

enum _KnowledgeIndexDialogResult { saved, submittedUnconfirmed, stale }

String _formatBytes(int bytes) {
  if (bytes <= 0) return '大小未知';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
