import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_form_components.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/ai_resource_controllers.dart';
import 'package:thingconnect/features/agents/role_import.dart';
import 'package:thingconnect/features/agents/role_types.dart';

class AgentEditorPane extends ConsumerStatefulWidget {
  const AgentEditorPane({
    required this.deviceId,
    this.roleId,
    this.readOnlyRole,
    super.key,
  });

  final String deviceId;
  final String? roleId;
  final AgentRole? readOnlyRole;

  @override
  ConsumerState<AgentEditorPane> createState() => _AgentEditorPaneState();
}

class _AgentEditorPaneState extends ConsumerState<AgentEditorPane>
    with WidgetsBindingObserver {
  int _tab = 0;
  bool _speech = false;
  @override
  void didUpdateWidget(AgentEditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deviceId != widget.deviceId ||
        oldWidget.roleId != widget.roleId) {
      _tab = 0;
      _speech = false;
    }
  }

  var _allowPop = false;
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _promptController = TextEditingController();
  final _welcomeController = TextEditingController();

  AgentEditorKey get _editorKey =>
      AgentEditorKey(deviceId: widget.deviceId, roleId: widget.roleId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      final role = widget.readOnlyRole;
      if (role == null) {
        unawaited(
          ref
              .read(agentEditorControllerProvider(_editorKey).notifier)
              .stopVoicePreview(),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameController.dispose();
    _descriptionController.dispose();
    _promptController.dispose();
    _welcomeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final readOnlyRole = widget.readOnlyRole;
    final editorProvider = agentEditorControllerProvider(_editorKey);
    final editorState = readOnlyRole == null ? ref.watch(editorProvider) : null;
    final editorController = readOnlyRole == null
        ? ref.read(editorProvider.notifier)
        : null;
    final draft = readOnlyRole == null
        ? editorState!.draft
        : AgentDraft.fromRole(readOnlyRole);
    final isSaving = editorState?.isSaving ?? false;
    final draftControlsEnabled = readOnlyRole == null && !isSaving;
    final isDirty = editorController?.isDirty ?? false;
    final workspaceProvider = agentWorkspaceControllerProvider(widget.deviceId);
    final workspaceState = ref.watch(workspaceProvider);
    final workspaceController = ref.read(workspaceProvider.notifier);
    final catalogProvider = aiResourceCatalogControllerProvider;
    final catalog = ref.watch(catalogProvider);
    final catalogController = ref.read(catalogProvider.notifier);

    if (editorState?.isLoading ?? false) {
      return const Center(child: CircularProgressIndicator());
    }
    if (editorState?.loadError case final message?) {
      final staleOrForbidden =
          editorState?.loadBusinessCode == 40300 ||
          editorState?.loadBusinessCode == 40400;
      return AppErrorView(
        message: message,
        onRetry: staleOrForbidden ? null : editorController?.load,
        actionLabel: staleOrForbidden ? '返回角色列表' : null,
        onAction: staleOrForbidden
            ? () async {
                await workspaceController.refresh();
                if (context.mounted) {
                  context.go(AppRoutes.agentDevicePath(widget.deviceId));
                }
              }
            : null,
      );
    }
    _syncTextController(_nameController, draft.name);
    _syncTextController(_descriptionController, draft.description);
    _syncTextController(_promptController, draft.prompt);
    _syncTextController(_welcomeController, draft.welcomeText);
    final ttsProvider =
        ((draft.source?.serviceConfig['config'] as Map?)?['tts']
            as Map?)?['provider'];
    final canChangeVoice =
        draftControlsEnabled &&
        (ttsProvider == null ||
            ttsProvider == 'ali-tts' ||
            ttsProvider == 've-seed-tts-2');
    final knowledgeIndexes = catalog.knowledgeIndexes;
    final knowledgeCatalogConfirmed =
        knowledgeIndexes != null &&
        !catalog.isLoadingKnowledge &&
        catalog.knowledgeError == null;
    final selectedKnowledgeId = draft.knowledgeIndexId;
    final selectedKnowledgeExists =
        selectedKnowledgeId != null &&
        knowledgeIndexes?.any((index) => index.id == selectedKnowledgeId) ==
            true;
    final selectedKnowledgeMissing =
        selectedKnowledgeId != null &&
        knowledgeCatalogConfirmed &&
        !selectedKnowledgeExists;
    final knowledgeHelperText = switch ((
      catalog.knowledgeError,
      catalog.isLoadingKnowledge,
      knowledgeIndexes,
      selectedKnowledgeMissing,
    )) {
      (final String error, _, _, _) => '$error；当前选择会保留',
      (null, true, null, _) => '正在加载知识库目录，当前选择会保留',
      (null, false, null, _) => '知识库目录尚未确认，当前选择会保留',
      (null, _, _, true) => '当前知识库已失效，可清除关联或选择其他知识库',
      _ => null,
    };

    return PopScope(
      canPop: _allowPop || (!isDirty && !isSaving),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || isSaving || !isDirty) {
          return;
        }
        final discard = await showAppConfirmDialog(
          context,
          title: '放弃未保存修改？',
          message: '当前角色草稿尚未保存，返回后这些修改会丢失。',
          confirmLabel: '放弃修改',
          destructive: true,
        );
        if (!mounted || !discard) {
          return;
        }
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pop();
        });
      },
      child: SingleChildScrollView(
        key: const Key('agent-editor-scroll'),
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (readOnlyRole == null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.roleId == null ? '新建角色' : '编辑角色',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('agent-save-action'),
                          onPressed:
                              editorState!.isSaving ||
                                  workspaceState.isMutating ||
                                  editorState.createQuotaReached
                              ? null
                              : () async {
                                  if (editorState.savedRoleId != null &&
                                      (!await showAppConfirmDialog(
                                            context,
                                            title: '保存角色',
                                            message:
                                                '保存会替换现有角色的配置及关联资源，并影响正在使用它的设备。',
                                            confirmLabel: '保存',
                                          ) ||
                                          !context.mounted)) {
                                    return;
                                  }
                                  final saved = await editorController!.save();
                                  if (!context.mounted || saved == null) {
                                    return;
                                  }
                                  AppSnackbar.showMessage(context, '智能体已保存');
                                  if (widget.roleId == null) {
                                    context.replace(
                                      AppRoutes.agentEditPath(
                                        widget.deviceId,
                                        saved.id,
                                      ),
                                    );
                                  }
                                },
                          icon: editorState.isSaving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            editorState.createQuotaReached ? '额度已用尽' : '保存',
                          ),
                        ),
                      ),
                    ],
                  ),
                if (readOnlyRole != null)
                  const AppInlineNotice(
                    message: '这是系统默认角色，只能查看。要自定义请新建角色。',
                    tone: AppStatusTone.warning,
                  ),
                if (readOnlyRole != null) const SizedBox(height: AppSpacing.md),
                if (readOnlyRole == null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed:
                          isSaving ||
                              workspaceState.isMutating ||
                              editorState!.createQuotaReached
                          ? null
                          : () async {
                              if (isDirty &&
                                  !await showAppConfirmDialog(
                                    context,
                                    title: '导入角色配置',
                                    message: '保存导入结果后将替换未保存的编辑，继续吗？',
                                  )) {
                                return;
                              }
                              if (!context.mounted) return;
                              final id = await Navigator.of(context)
                                  .push<String>(
                                    MaterialPageRoute(
                                      builder: (_) => RoleImport(
                                        id: widget.roleId,
                                        taken: {
                                          for (final role
                                              in workspaceState.roles ??
                                                  <AgentRole>[])
                                            role.name,
                                        },
                                      ),
                                    ),
                                  );
                              if (!context.mounted || id == null) return;
                              await workspaceController.refresh();
                              if (!context.mounted) return;
                              if (widget.roleId == null) {
                                context.replace(
                                  AppRoutes.agentEditPath(widget.deviceId, id),
                                );
                              } else {
                                await editorController!.load();
                              }
                            },
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(widget.roleId == null ? '从文件导入' : '导入角色配置'),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      for (final tab in ['角色', '模型与记忆', '扩展能力'].indexed)
                        Expanded(
                          flex: tab.$1 == 0 ? 3 : 5,
                          child: Semantics(
                            selected: _tab == tab.$1,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: _tab == tab.$1
                                    ? Colors.white
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                              ),
                              onPressed: () {
                                FocusScope.of(context).unfocus();
                                unawaited(editorController?.stopVoicePreview());
                                setState(() => _tab = tab.$1);
                              },
                              child: Text(tab.$2, textAlign: TextAlign.center),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_tab == 0) ...[
                  AgentFormSection(
                    title: '基础与行为',
                    child: Column(
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextFormField(
                                key: ValueKey<String>(
                                  'agent-name-${widget.roleId ?? 'new'}',
                                ),
                                controller: _nameController,
                                style: AgentFormTextStyles.input(context),
                                readOnly: !draftControlsEnabled,
                                decoration: InputDecoration(
                                  labelText: '智能体名称 *',
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                  errorText:
                                      editorState?.validationErrors['name'],
                                ),
                                onChanged: (value) => _updateDraft(
                                  editorController,
                                  (current) => current.copyWith(name: value),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: widget.roleId == null
                                  ? DropdownButtonFormField<String>(
                                      isExpanded: true,
                                      initialValue: draft.region,
                                      decoration: const InputDecoration(
                                        labelText: '地域',
                                        floatingLabelBehavior:
                                            FloatingLabelBehavior.always,
                                      ),
                                      items: const [
                                        DropdownMenuItem(
                                          value: 'cn01',
                                          child: Text('国内'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'sg01',
                                          child: Text('海外'),
                                        ),
                                      ],
                                      onChanged: !draftControlsEnabled
                                          ? null
                                          : (s) => _updateDraft(
                                              editorController,
                                              (d) => d.copyWith(region: s),
                                            ),
                                    )
                                  : Text(
                                      '地域 · ${switch (draft.region) {
                                        'cn01' => '国内',
                                        'sg01' => '海外',
                                        '' => '地域未标注',
                                        _ => draft.region,
                                      }}',
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _descriptionController,
                          style: AgentFormTextStyles.input(context),
                          readOnly: !draftControlsEnabled,
                          decoration: const InputDecoration(labelText: '描述'),
                          onChanged: (value) => _updateDraft(
                            editorController,
                            (current) => current.copyWith(description: value),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        if (editorController != null)
                          TextButton(
                            onPressed: !canChangeVoice
                                ? null
                                : () async {
                                    await editorController.stopVoicePreview();
                                    if (!context.mounted) return;
                                    final next =
                                        await Navigator.push<AgentDraft>(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => RoleTypes(
                                              draft: draft,
                                              voices:
                                                  editorState?.voices ??
                                                  const [],
                                              controller: editorController,
                                            ),
                                          ),
                                        );
                                    if (context.mounted) {
                                      await editorController.stopVoicePreview();
                                      if (context.mounted &&
                                          next != null &&
                                          editorController.currentDraft ==
                                              draft) {
                                        editorController.updateDraft(next);
                                      }
                                    }
                                  },
                            child: Text(
                              draft.typeId.isEmpty
                                  ? '选择角色类型'
                                  : '角色类型 · ${draft.typeId}',
                            ),
                          ),
                        TextFormField(
                          key: ValueKey<String>(
                            'agent-prompt-${widget.roleId ?? 'new'}',
                          ),
                          controller: _promptController,
                          style: AgentFormTextStyles.input(context),
                          readOnly: !draftControlsEnabled,
                          minLines: 4,
                          maxLines: 8,
                          decoration: InputDecoration(
                            labelText: '角色设定 *',
                            alignLabelWithHint: true,
                            errorText: editorState?.validationErrors['prompt'],
                          ),
                          onChanged: (value) => _updateDraft(
                            editorController,
                            (current) => current.copyWith(
                              prompt: value,
                              custom: current.typeId.isNotEmpty,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: ExpansionTile(
                      key: ValueKey(_editorKey),
                      title: const Text('语音设置'),
                      initiallyExpanded: _speech,
                      onExpansionChanged: (open) {
                        _speech = open;
                        if (!open) {
                          unawaited(editorController?.stopVoicePreview());
                        }
                      },
                      childrenPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                      ),
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Wrap(
                              spacing: AppSpacing.xs,
                              children:
                                  const <(String, String)>[
                                        ('', '全部'),
                                        ('zh', '中文'),
                                        ('en', '英文'),
                                        ('ja', '日文'),
                                        ('ko', '韩文'),
                                      ]
                                      .map((entry) {
                                        return ChoiceChip(
                                          label: Text(entry.$2),
                                          selected:
                                              (editorState?.voiceLanguage ??
                                                  '') ==
                                              entry.$1,
                                          onSelected: !canChangeVoice
                                              ? null
                                              : (_) => unawaited(
                                                  editorController?.loadVoices(
                                                    language: entry.$1,
                                                  ),
                                                ),
                                        );
                                      })
                                      .toList(growable: false),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            if (editorState?.isLoadingVoices ?? false)
                              const LinearProgressIndicator()
                            else if (editorState?.voicesError
                                case final message?)
                              AppInlineNotice(
                                message: message,
                                tone: AppStatusTone.warning,
                              )
                            else
                              Builder(
                                builder: (context) {
                                  final choices = <String, AgentVoice>{
                                    for (final v
                                        in editorState?.voices ??
                                            <AgentVoice>[])
                                      if (const [
                                        '',
                                        'seed-tts-2.0',
                                        'cosyvoice-v3',
                                        'cosyvoice-v3-flash',
                                      ].contains(v.model))
                                        '${v.model}/${v.id}': v,
                                  };
                                  final value = draft.voiceId.isEmpty
                                      ? ''
                                      : '${draft.voiceModel}/${draft.voiceId}';
                                  if (value.isNotEmpty) {
                                    choices.putIfAbsent(
                                      value,
                                      () =>
                                          choices.values
                                              .where(
                                                (v) =>
                                                    v.id == draft.voiceId &&
                                                    draft.voiceModel.isEmpty,
                                              )
                                              .firstOrNull ??
                                          AgentVoice(
                                            id: draft.voiceId,
                                            name: draft.voiceId,
                                            languages: [],
                                            sampleUrl: null,
                                            model: draft.voiceModel,
                                          ),
                                    );
                                  }
                                  final selected = choices[value];
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Expanded(
                                        child: DropdownButtonFormField<String>(
                                          isExpanded: true,
                                          key: ValueKey<String>(
                                            'voice-${draft.voiceModel}-${draft.voiceId}-${editorState?.voiceLanguage}',
                                          ),
                                          initialValue: value,
                                          style: AgentFormTextStyles.input(
                                            context,
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: '音色',
                                          ),
                                          items: <DropdownMenuItem<String>>[
                                            const DropdownMenuItem(
                                              value: '',
                                              child: Text('未选择'),
                                            ),
                                            ...choices.entries.map(
                                              (voice) => DropdownMenuItem(
                                                value: voice.key,
                                                child: Text(voice.value.name),
                                              ),
                                            ),
                                          ],
                                          onChanged: !canChangeVoice
                                              ? null
                                              : (value) {
                                                  unawaited(
                                                    editorController
                                                        ?.stopVoicePreview(),
                                                  );
                                                  final voice = choices[value];
                                                  final model =
                                                      voice?.model ?? '';
                                                  final reset =
                                                      model != draft.voiceModel;
                                                  final normal =
                                                      model == 'seed-tts-2.0'
                                                      ? 0.0
                                                      : 1.0;
                                                  _updateDraft(
                                                    editorController,
                                                    (current) =>
                                                        current.copyWith(
                                                          voiceId:
                                                              voice?.id ?? '',
                                                          voiceModel: model,
                                                          rate: reset
                                                              ? normal
                                                              : null,
                                                          pitch: reset
                                                              ? normal
                                                              : null,
                                                        ),
                                                  );
                                                },
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      IconButton.filledTonal(
                                        key: const Key('voice-preview-action'),
                                        tooltip:
                                            selected?.hasHttpsSample == true
                                            ? '试听音色'
                                            : '暂无 HTTPS 试听',
                                        onPressed:
                                            readOnlyRole == null &&
                                                selected?.hasHttpsSample == true
                                            ? () => editorController
                                                  ?.previewVoice(selected!)
                                            : null,
                                        icon: Icon(
                                          editorState?.isPreviewing == true
                                              ? Icons.stop_rounded
                                              : Icons.play_arrow_rounded,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            if (editorState?.previewError
                                case final message?) ...<Widget>[
                              const SizedBox(height: AppSpacing.xs),
                              AppInlineNotice(
                                message: message,
                                tone: AppStatusTone.warning,
                              ),
                            ],
                            const SizedBox(height: AppSpacing.md),
                            AgentValueSlider(
                              seed: draft.voiceModel == 'seed-tts-2.0',
                              label: '语速',
                              value: draft.rate,
                              enabled: canChangeVoice,
                              onChanged: (value) => _updateDraft(
                                editorController,
                                (current) => current.copyWith(rate: value),
                              ),
                            ),
                            AgentValueSlider(
                              seed: draft.voiceModel == 'seed-tts-2.0',
                              label: '音调',
                              value: draft.pitch,
                              enabled: canChangeVoice,
                              onChanged: (value) => _updateDraft(
                                editorController,
                                (current) => current.copyWith(pitch: value),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ] else if (_tab == 1) ...[
                  AgentFormSection(
                    title: '模型与记忆',
                    child: Column(
                      children: [
                        DropdownButtonFormField<String>(
                          key: ValueKey<String>('model-${draft.model}'),
                          initialValue: draft.model,
                          style: AgentFormTextStyles.input(context),
                          decoration: InputDecoration(
                            labelText: '模型',
                            errorText: editorState?.validationErrors['model'],
                          ),
                          isExpanded: true,
                          items: {...AgentDraft.supportedModels, draft.model}
                              .map(
                                (model) => DropdownMenuItem(
                                  value: model,
                                  child: Text(model.isEmpty ? '沿用基础配置' : model),
                                ),
                              )
                              .toList(growable: false),
                          onChanged: !draftControlsEnabled
                              ? null
                              : (value) => _updateDraft(
                                  editorController,
                                  (current) => current.copyWith(model: value),
                                ),
                        ),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '长期记忆',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.inkSoft),
                          ),
                          value: draft.longTermMemoryEnabled,
                          onChanged: !draftControlsEnabled
                              ? null
                              : (value) => _updateDraft(
                                  editorController,
                                  (current) => current.copyWith(
                                    longTermMemoryEnabled: value,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  AgentFormSection(
                    title: '视频与欢迎语',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SwitchListTile(
                          title: const Text('视频识别'),
                          value: draft.video ?? false,
                          onChanged: !draftControlsEnabled
                              ? null
                              : (v) => _updateDraft(
                                  editorController,
                                  (d) => d.copyWith(video: v),
                                ),
                        ),
                        const Text('允许 AI 理解设备上传的视频画面。未单独设置时沿用基础配置。'),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          controller: _welcomeController,
                          style: AgentFormTextStyles.input(context),
                          readOnly: !draftControlsEnabled,
                          decoration: InputDecoration(
                            labelText: draft.randomWelcome
                                ? 'AI 欢迎语提示词'
                                : '开场白',
                            errorText: editorState?.validationErrors['welcome'],
                          ),
                          onChanged: (value) => _updateDraft(
                            editorController,
                            (current) => current.copyWith(welcomeText: value),
                          ),
                        ),
                        CheckboxListTile(
                          title: const Text('AI 随机欢迎语'),
                          value: draft.randomWelcome,
                          onChanged: !draftControlsEnabled
                              ? null
                              : (v) => _updateDraft(
                                  editorController,
                                  (d) => d.copyWith(
                                    randomWelcome: v,
                                    welcomeText: v!
                                        ? '请用温暖自然的语气向用户打招呼，控制在20字以内，每次尽量换一种表达。'
                                        : '你好呀，今天过得怎么样？',
                                  ),
                                ),
                        ),
                        const Text('切换随机欢迎语会重置为默认内容。启用后，输入内容作为 AI 提示词。'),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _Resources(
                    label: '知识库',
                    count: selectedKnowledgeId == null ? 0 : 1,
                    children: [
                      DropdownButtonFormField<String>(
                        key: ValueKey<String>(
                          'knowledge-${draft.knowledgeIndexId}',
                        ),
                        isExpanded: true,
                        initialValue: selectedKnowledgeId ?? '',
                        style: AgentFormTextStyles.input(context),
                        decoration: InputDecoration(
                          labelText: '知识库',
                          helperText: knowledgeHelperText,
                        ),
                        items: <DropdownMenuItem<String>>[
                          const DropdownMenuItem(value: '', child: Text('无')),
                          if (selectedKnowledgeId != null &&
                              !selectedKnowledgeExists)
                            DropdownMenuItem<String>(
                              value: selectedKnowledgeId,
                              child: Text(
                                !knowledgeCatalogConfirmed
                                    ? '$selectedKnowledgeId（目录未确认，已保留）'
                                    : '$selectedKnowledgeId（已失效，可清除）',
                              ),
                            ),
                          ...(knowledgeIndexes ?? const []).map(
                            (index) => DropdownMenuItem<String>(
                              value: index.id,
                              child: Text(index.name),
                            ),
                          ),
                        ],
                        onChanged:
                            !draftControlsEnabled || !knowledgeCatalogConfirmed
                            ? null
                            : (value) async {
                                if (selectedKnowledgeId != null &&
                                    selectedKnowledgeId != value &&
                                    !await showAppConfirmDialog(
                                      context,
                                      title: '更改知识库关联',
                                      message: '保存角色后原知识库将不再关联，文件会保留。',
                                      confirmLabel: '继续',
                                    )) {
                                  return;
                                }
                                if (!mounted ||
                                    editorController?.currentDraft != draft) {
                                  return;
                                }
                                final latest = ref.read(catalogProvider);
                                final confirmed =
                                    latest.knowledgeIndexes != null &&
                                    !latest.isLoadingKnowledge &&
                                    latest.knowledgeError == null;
                                final normalized = value?.trim() ?? '';
                                if (!confirmed ||
                                    (normalized.isNotEmpty &&
                                        latest.knowledgeIndexes!.every(
                                          (index) => index.id != normalized,
                                        ))) {
                                  return;
                                }
                                _updateDraft(
                                  editorController,
                                  (current) => current.copyWith(
                                    knowledgeIndexId: normalized.isEmpty
                                        ? null
                                        : normalized,
                                  ),
                                );
                              },
                      ),
                      if (selectedKnowledgeMissing)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const Key(
                              'agent-clear-missing-knowledge-action',
                            ),
                            onPressed: draftControlsEnabled
                                ? () async {
                                    if (!await showAppConfirmDialog(
                                          context,
                                          title: '清除失效知识库',
                                          message: '仅移除本角色的关联，知识库文件会保留。',
                                          confirmLabel: '清除',
                                        ) ||
                                        !context.mounted ||
                                        editorController?.currentDraft !=
                                            draft) {
                                      return;
                                    }
                                    final latest = ref.read(catalogProvider);
                                    final stillMissing =
                                        latest.knowledgeIndexes != null &&
                                        !latest.isLoadingKnowledge &&
                                        latest.knowledgeError == null &&
                                        latest.knowledgeIndexes!.every(
                                          (index) =>
                                              index.id != selectedKnowledgeId,
                                        );
                                    if (!stillMissing) return;
                                    _updateDraft(
                                      editorController,
                                      (current) => current.copyWith(
                                        knowledgeIndexId: null,
                                      ),
                                    );
                                  }
                                : null,
                            icon: const Icon(Icons.link_off_rounded),
                            label: const Text('清除已失效知识库关联'),
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('agent-manage-knowledge-action'),
                          onPressed: draftControlsEnabled
                              ? () => _openKnowledge(editorController)
                              : null,
                          icon: const Icon(Icons.library_books_outlined),
                          label: const Text('管理知识库和文件'),
                        ),
                      ),
                    ],
                  ),
                  _Resources(
                    label: 'MCP 工具',
                    count: draft.mcpToolIds.length,
                    children: [
                      AgentMultiSelect(
                        key: const Key('agent-mcp-tool-selector'),
                        emptyLabel: catalog.isLoadingMcp
                            ? '加载中…'
                            : catalog.mcpError ?? '暂无可用 MCP 工具',
                        options: {
                          for (final tool in catalog.mcpTools ?? const [])
                            if (readOnlyRole == null ||
                                draft.mcpToolIds.contains(tool.id))
                              tool.id: tool.name,
                        },
                        optionsLoaded:
                            catalog.mcpTools != null &&
                            !catalog.isLoadingMcp &&
                            catalog.mcpError == null,
                        selectedIds: draft.mcpToolIds.toSet(),
                        canChange: (id, listed) {
                          final latest = ref.read(catalogProvider);
                          final confirmed =
                              latest.mcpTools != null &&
                              !latest.isLoadingMcp &&
                              latest.mcpError == null;
                          final isListed =
                              latest.mcpTools?.any((tool) => tool.id == id) ??
                              false;
                          return confirmed && isListed == listed;
                        },
                        enabled: draftControlsEnabled,
                        onChanged: (ids) => _updateDraft(
                          editorController,
                          (current) => current.copyWith(
                            mcpToolIds: ids.toList(growable: false),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('agent-manage-mcp-action'),
                          onPressed: draftControlsEnabled
                              ? () async {
                                  await editorController?.stopVoicePreview();
                                  if (!context.mounted) {
                                    return;
                                  }
                                  await context.push<void>(
                                    AppRoutes.agentMcpPath(widget.deviceId),
                                  );
                                  if (mounted) {
                                    await catalogController.refreshMcp();
                                  }
                                }
                              : null,
                          icon: const Icon(Icons.extension_outlined),
                          label: const Text('管理 MCP 工具'),
                        ),
                      ),
                    ],
                  ),
                  _Resources(
                    label: '设备插件',
                    count: draft.devicePluginIds.length,
                    children: [
                      AgentMultiSelect(
                        key: const Key('agent-plugin-selector'),
                        emptyLabel: catalog.isLoadingPlugins
                            ? '加载中…'
                            : catalog.pluginsError ?? '暂无可用设备插件',
                        options: {
                          for (final tool in catalog.plugins ?? const [])
                            if (readOnlyRole == null ||
                                draft.devicePluginIds.contains(tool.id))
                              tool.id: tool.name,
                        },
                        optionsLoaded:
                            catalog.plugins != null &&
                            !catalog.isLoadingPlugins &&
                            catalog.pluginsError == null,
                        selectedIds: draft.devicePluginIds.toSet(),
                        canChange: (id, listed) {
                          final latest = ref.read(catalogProvider);
                          final confirmed =
                              latest.plugins != null &&
                              !latest.isLoadingPlugins &&
                              latest.pluginsError == null;
                          final isListed =
                              latest.plugins?.any((tool) => tool.id == id) ??
                              false;
                          return confirmed && isListed == listed;
                        },
                        enabled: draftControlsEnabled,
                        onChanged: (ids) => _updateDraft(
                          editorController,
                          (current) => current.copyWith(
                            devicePluginIds: ids.toList(growable: false),
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const Key('agent-manage-plugin-action'),
                          onPressed: draftControlsEnabled
                              ? () async {
                                  await editorController?.stopVoicePreview();
                                  if (!context.mounted) {
                                    return;
                                  }
                                  await context.push<void>(
                                    AppRoutes.agentPluginsPath(widget.deviceId),
                                  );
                                  if (mounted) {
                                    await catalogController.refreshPlugins();
                                  }
                                }
                              : null,
                          icon: const Icon(Icons.extension_outlined),
                          label: const Text('管理设备插件'),
                        ),
                      ),
                    ],
                  ),
                ],
                if (editorState?.actionError case final message?) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  AppInlineNotice(message: message, tone: AppStatusTone.danger),
                ],
                if (workspaceState.actionError case final message?) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  AppInlineNotice(message: message, tone: AppStatusTone.danger),
                ],
                const SizedBox(height: AppSpacing.lg),
                if (readOnlyRole != null)
                  FilledButton.icon(
                    key: const Key('agent-restore-default-action'),
                    onPressed:
                        workspaceState.isMutating ||
                            workspaceState.effectiveRoleId == readOnlyRole.id
                        ? null
                        : () async {
                            final ok = await workspaceController
                                .restoreDefaultRole();
                            if (context.mounted && ok) {
                              AppSnackbar.showMessage(context, '已恢复系统默认角色');
                            }
                          },
                    icon: const Icon(Icons.restore_rounded),
                    label: Text(
                      workspaceState.effectiveRoleId == readOnlyRole.id
                          ? '当前设备使用中'
                          : '恢复默认角色',
                    ),
                  )
                else ...<Widget>[
                  Row(
                    children: <Widget>[
                      if (editorState!.savedRoleId != null) ...<Widget>[
                        const SizedBox(width: AppSpacing.sm),
                        OutlinedButton.icon(
                          key: const Key('agent-delete-action'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                          ),
                          onPressed:
                              workspaceState.isMutating || editorState.isSaving
                              ? null
                              : () async {
                                  final confirmed = await showAppConfirmDialog(
                                    context,
                                    title: '删除角色',
                                    message: '删除后不能恢复，未保存的修改也会丢弃。已绑定设备会尝试恢复默认。',
                                    confirmLabel: '删除',
                                    destructive: true,
                                  );
                                  if (!confirmed || !context.mounted) {
                                    return;
                                  }
                                  final ok = await workspaceController
                                      .deleteRole(editorState.savedRoleId!);
                                  if (!context.mounted || !ok) {
                                    return;
                                  }
                                  AppSnackbar.showMessage(context, '智能体已删除');
                                  context.go(
                                    AppRoutes.agentDevicePath(widget.deviceId),
                                  );
                                },
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: const Text('删除'),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    key: const Key('agent-bind-action'),
                    onPressed:
                        workspaceState.isMutating ||
                            editorState.isSaving ||
                            editorState.savedRoleId == null
                        ? null
                        : () async {
                            if (editorController!.isDirty) {
                              AppSnackbar.showError(context, '请先保存角色修改');
                              return;
                            }
                            if (!await showAppConfirmDialog(
                                  context,
                                  title: '切换 AI 角色',
                                  message: '为此设备使用“${draft.name}”？',
                                  confirmLabel: '切换',
                                ) ||
                                !context.mounted) {
                              return;
                            }
                            final ok = await workspaceController.bindRole(
                              editorState.savedRoleId!,
                            );
                            if (context.mounted && ok) {
                              AppSnackbar.showMessage(context, '已绑定到当前设备');
                            }
                          },
                    icon: const Icon(Icons.link_rounded),
                    label: Text(
                      editorState.savedRoleId == workspaceState.effectiveRoleId
                          ? '当前设备使用中'
                          : editorState.savedRoleId == null
                          ? '保存后再绑定'
                          : '绑定到当前设备',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _syncTextController(TextEditingController controller, String value) {
    if (controller.text == value) {
      return;
    }
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _updateDraft(
    AgentEditorController? controller,
    AgentDraft Function(AgentDraft current) update,
  ) {
    if (controller == null) {
      return;
    }
    controller.updateDraft(update(controller.currentDraft));
  }

  Future<void> _openKnowledge(AgentEditorController? controller) async {
    await controller?.stopVoicePreview();
    if (!mounted) {
      return;
    }
    final selected = await context.push<String>(
      AppRoutes.agentKnowledgePath(widget.deviceId),
    );
    if (!context.mounted) {
      return;
    }
    await ref
        .read(aiResourceCatalogControllerProvider.notifier)
        .refreshKnowledge();
    if (!mounted) return;
    if (selected != null) {
      final old = controller?.currentDraft.knowledgeIndexId;
      if (old != null &&
          old != selected &&
          ref
                  .read(aiResourceCatalogControllerProvider)
                  .knowledgeIndexes
                  ?.any((e) => e.id == selected) ==
              true) {
        if (!await showAppConfirmDialog(
              context,
              title: '更改知识库关联',
              message: '保存角色后将使用新知识库，原文件会保留。',
              confirmLabel: '继续',
            ) ||
            !mounted ||
            controller?.currentDraft.knowledgeIndexId != old) {
          return;
        }
      }
      final catalog = ref.read(aiResourceCatalogControllerProvider);
      final selectedIsConfirmed =
          catalog.knowledgeIndexes != null &&
          !catalog.isLoadingKnowledge &&
          catalog.knowledgeError == null &&
          catalog.knowledgeIndexes!.any((index) => index.id == selected);
      if (selectedIsConfirmed) {
        _updateDraft(
          controller,
          (current) => current.copyWith(knowledgeIndexId: selected),
        );
      } else if (mounted) {
        AppSnackbar.showError(context, '知识库目录未确认该选择，已保留原选择');
      }
    }
  }
}

class _Resources extends StatelessWidget {
  const _Resources({
    required this.label,
    required this.count,
    required this.children,
  });
  final String label;
  final int count;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: Text(label),
      subtitle: Text('已选 $count'),
      initiallyExpanded: false,
      childrenPadding: const EdgeInsets.symmetric(horizontal: 14),
      children: children,
    ),
  );
}
