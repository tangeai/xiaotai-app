import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_empty_view.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_editor_page.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/role_import.dart';
import 'package:thingconnect/features/devices/device_models.dart';

class AgentWorkspacePage extends ConsumerWidget {
  const AgentWorkspacePage({
    required this.deviceId,
    this.initialRoleId,
    this.createNew = false,
    this.device,
    super.key,
  });

  final String deviceId;
  final String? initialRoleId;
  final bool createNew;
  final DeviceSummary? device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = agentWorkspaceControllerProvider(deviceId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI 角色'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新 AI 角色',
            onPressed: state.isRefreshing ? null : controller.refresh,
            icon: state.isRefreshing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (state.isLoading && !state.hasLoaded) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!state.hasLoaded) {
              return AppErrorView(
                message: state.loadError ?? 'AI 角色加载失败',
                onRetry: controller.load,
              );
            }

            final roles = _allRoles(state);
            final selectedId = createNew
                ? null
                : initialRoleId ?? state.effectiveRoleId;
            final selectedRole = selectedId == null
                ? null
                : roles.cast<AgentRole?>().firstWhere(
                    (role) => role?.id == selectedId,
                    orElse: () => null,
                  );
            final isWide = constraints.maxWidth >= 720;
            if (!isWide && (createNew || initialRoleId != null)) {
              return AgentEditorPane(
                deviceId: deviceId,
                roleId: createNew ? null : initialRoleId,
                readOnlyRole: selectedRole?.id == state.defaultRole?.id
                    ? selectedRole
                    : null,
              );
            }

            final editorNavigationLocked =
                isWide &&
                (createNew ||
                    (selectedId != null &&
                        selectedId != state.defaultRole?.id)) &&
                ref.watch(
                  agentEditorControllerProvider(
                    AgentEditorKey(
                      deviceId: deviceId,
                      roleId: createNew ? null : selectedId,
                    ),
                  ).select((editorState) => editorState.isSaving),
                );

            final dirty =
                isWide &&
                (createNew ||
                    (selectedId != null &&
                        selectedId != state.defaultRole?.id)) &&
                ref.watch(
                  agentEditorControllerProvider(
                    AgentEditorKey(
                      deviceId: deviceId,
                      roleId: createNew ? null : selectedId,
                    ),
                  ).select((s) => s.isDirty),
                );
            final list = _AgentRoleList(
              onSwitch: dirty || editorNavigationLocked || state.isMutating
                  ? null
                  : (role) async {
                      if (!await showAppConfirmDialog(
                            context,
                            title: '切换 AI 角色',
                            message: '为此设备使用“${role.name}”？',
                            confirmLabel: '切换',
                          ) ||
                          !context.mounted) {
                        return;
                      }
                      if (role.id == state.defaultRole?.id) {
                        await controller.restoreDefaultRole();
                      } else {
                        await controller.bindRole(role.id);
                      }
                    },
              deviceId: deviceId,
              deviceName: device?.displayName,
              state: state,
              roles: roles,
              selectedRoleId: selectedId,
              navigationEnabled: !editorNavigationLocked,
              onSearch: controller.setSearchQuery,
              onSelectRole: isWide
                  ? (roleId) => _replaceEditor(
                      context,
                      ref,
                      state: state,
                      currentRoleId: createNew ? null : selectedId,
                      editingNewRole: createNew,
                      nextPath: AppRoutes.agentEditPath(deviceId, roleId),
                    )
                  : (roleId) => context.push<void>(
                      AppRoutes.agentEditPath(deviceId, roleId),
                    ),
              onCreate: isWide
                  ? () => _replaceEditor(
                      context,
                      ref,
                      state: state,
                      currentRoleId: createNew ? null : selectedId,
                      editingNewRole: createNew,
                      nextPath: AppRoutes.agentNewPath(deviceId),
                    )
                  : () => context.push<void>(AppRoutes.agentNewPath(deviceId)),
            );
            if (!isWide) {
              return list;
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(width: 320, child: list),
                const VerticalDivider(width: 1),
                Expanded(
                  child: createNew
                      ? AgentEditorPane(deviceId: deviceId)
                      : selectedRole == null && selectedId == null
                      ? const AppEmptyView(
                          title: '选择或新建智能体',
                          description: '从左侧选择角色进行查看或编辑',
                          icon: Icons.smart_toy_outlined,
                        )
                      : AgentEditorPane(
                          deviceId: deviceId,
                          roleId: selectedId,
                          readOnlyRole:
                              selectedRole?.id == state.defaultRole?.id
                              ? selectedRole
                              : null,
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _replaceEditor(
    BuildContext context,
    WidgetRef ref, {
    required AgentWorkspaceState state,
    required String? currentRoleId,
    required bool editingNewRole,
    required String nextPath,
  }) async {
    final currentPath = editingNewRole
        ? AppRoutes.agentNewPath(deviceId)
        : currentRoleId == null
        ? AppRoutes.agentDevicePath(deviceId)
        : AppRoutes.agentEditPath(deviceId, currentRoleId);
    if (currentPath == nextPath) {
      return;
    }
    final currentIsEditable =
        editingNewRole ||
        (currentRoleId != null && currentRoleId != state.defaultRole?.id);
    if (currentIsEditable) {
      final key = AgentEditorKey(
        deviceId: deviceId,
        roleId: editingNewRole ? null : currentRoleId,
      );
      final provider = agentEditorControllerProvider(key);
      final editor = ref.read(provider.notifier);
      if (ref.read(provider).isSaving) {
        return;
      }
      if (editor.isDirty) {
        final discard = await showAppConfirmDialog(
          context,
          title: '放弃未保存修改？',
          message: '切换角色后，当前草稿修改会丢失。',
          confirmLabel: '放弃修改',
          destructive: true,
        );
        if (!context.mounted || !discard) {
          return;
        }
      }
      await editor.stopVoicePreview();
      if (!context.mounted) {
        return;
      }
    }
    context.replace(nextPath);
  }
}

List<AgentRole> _allRoles(AgentWorkspaceState state) {
  final defaultRole = state.defaultRole;
  final custom = state.roles ?? const <AgentRole>[];
  if (defaultRole == null) {
    return custom;
  }
  return <AgentRole>[
    defaultRole,
    ...custom.where((role) => role.id != defaultRole.id),
  ];
}

class _AgentRoleList extends StatelessWidget {
  const _AgentRoleList({
    required this.deviceId,
    required this.state,
    required this.roles,
    required this.selectedRoleId,
    required this.navigationEnabled,
    required this.onSwitch,
    required this.onSearch,
    required this.onSelectRole,
    required this.onCreate,
    this.deviceName,
  });

  final String deviceId;
  final String? deviceName;
  final AgentWorkspaceState state;
  final List<AgentRole> roles;
  final String? selectedRoleId;
  final bool navigationEnabled;
  final ValueChanged<AgentRole>? onSwitch;
  final ValueChanged<String> onSearch;
  final ValueChanged<String> onSelectRole;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final filteredIds = state.filteredRoles.map((role) => role.id).toSet();
    final filtered = roles
        .where(
          (role) =>
              role.id == state.defaultRole?.id || filteredIds.contains(role.id),
        )
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppPageHeader(
                title: deviceName ?? '设备 $deviceId',
                subtitle: '我的角色',
                showSubtitle: false,
                trailingInTitleRow: true,
                trailing: FilledButton.icon(
                  key: const Key('agent-new-action'),
                  onPressed: navigationEnabled ? onCreate : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('创建角色'),
                ),
                titleStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontSize: 18,
                  color: AppColors.ink,
                ),
                subtitleStyle: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.subtle),
              ),
              const SizedBox(height: AppSpacing.md),
              if (state.effectiveRoleId != null &&
                  roles.any((r) => r.id == state.effectiveRoleId))
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    onPressed: navigationEnabled
                        ? () => onSelectRole(state.effectiveRoleId!)
                        : null,
                    label: Text(
                      '当前使用的角色 · ${roles.firstWhere((r) => r.id == state.effectiveRoleId).name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '我的角色（${filtered.length}）',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const Key('agent-search-field'),
                      onChanged: onSearch,
                      decoration: const InputDecoration(
                        hintText: '搜索角色',
                        isDense: true,
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              if (state.loadError case final message?) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                AppInlineNotice(message: message, tone: AppStatusTone.warning),
              ],
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const AppEmptyView(
                  title: '没有匹配的角色',
                  icon: Icons.smart_toy_outlined,
                )
              : ListView.separated(
                  key: const Key('agent-role-list'),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: AppSpacing.xs),
                  itemBuilder: (context, index) {
                    final role = filtered[index];
                    final isDefault = role.id == state.defaultRole?.id;
                    final inUse = role.id == state.effectiveRoleId;
                    final description =
                        role.userParams['description']?.toString() ??
                        role.agentConfig['prompt']?.toString() ??
                        '暂无描述';
                    return Card(
                      color: role.id == selectedRoleId
                          ? AppColors.primarySoft
                          : null,
                      child: ListTile(
                        key: ValueKey<String>('agent-role-${role.id}'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        dense: true,
                        title: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                role.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(color: AppColors.inkSoft),
                              ),
                            ),
                            if (inUse)
                              const AppStatusBadge(
                                label: '使用中',
                                tone: AppStatusTone.success,
                                fontSize: 12,
                              )
                            else if (isDefault)
                              const AppStatusBadge(
                                label: '默认',
                                tone: AppStatusTone.warning,
                                fontSize: 12,
                              ),
                          ],
                        ),
                        trailing: inUse
                            ? null
                            : TextButton(
                                onPressed: onSwitch == null
                                    ? null
                                    : () => onSwitch!(role),
                                child: const Text('切换'),
                              ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (navigationEnabled && !state.isMutating)
                              _RoleFiles(
                                role: role,
                                deviceId: deviceId,
                                taken: roles.map((e) => e.name).toSet(),
                                key: ValueKey(role.id),
                              ),
                          ],
                        ),
                        onTap: navigationEnabled
                            ? () => onSelectRole(role.id)
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _RoleFiles extends ConsumerStatefulWidget {
  const _RoleFiles({
    required this.role,
    required this.deviceId,
    required this.taken,
    super.key,
  });
  final AgentRole role;
  final String deviceId;
  final Set<String> taken;
  @override
  ConsumerState<_RoleFiles> createState() => _RoleFilesState();
}

class _RoleFilesState extends ConsumerState<_RoleFiles> {
  bool busy = false;
  Future<void> run(bool copy) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final guard = copy ? ref.read(copyGuardProvider) : null;
      final provider = agentWorkspaceControllerProvider(widget.deviceId);
      if (guard != null && await guard.pending()) {
        if (!mounted) return;
        if (!await ref.read(provider.notifier).refresh()) {
          throw StateError('未能核对角色列表');
        }
        if (!mounted || ref.read(copyGuardProvider) != guard) return;
        final names =
            ref.read(provider).roles?.map((e) => e.name).join('、') ?? '';

        if (!await showAppConfirmDialog(
              context,
              title: '确认已核对副本',
              message: '已刷新列表，请核对上次创建结果。当前角色为 $names。若云端仍在处理，继续创建可能生成另一份副本。',
              confirmLabel: '已核对',
            ) ||
            !mounted) {
          return;
        }
        await guard.clear();
      }
      if (!mounted || copy && ref.read(copyGuardProvider) != guard) return;
      if (!copy &&
          (!await showAppConfirmDialog(
                context,
                title: '导出角色配置',
                message: '文件保留角色配置及关联资源设置。长期记忆只迁移配置，已保存的记忆、设备绑定、会话和密钥不包含在文件中。',
                confirmLabel: '导出',
              ) ||
              !mounted)) {
        return;
      }
      final response = await ref
          .read(apiClientProvider)
          .get(
            '/v1/ai/roles/${Uri.encodeComponent(widget.role.id)}/export',
            serviceKind: ServiceKind.ai,
            decode: (raw) => (raw as Map)['document'] as String,
          );
      if (!mounted) return;
      final document = response.data;
      roleCredentials(document);
      if (copy) {
        if (ref.read(copyGuardProvider) != guard) return;
        final known =
            ref.read(provider).roles?.map((r) => r.id).toSet() ?? <String>{};
        final result = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (_) => RoleImport(
              taken: widget.taken,
              source: document,
              knownIds: known,
            ),
          ),
        );
        if (mounted && result != null) {
          await ref
              .read(agentWorkspaceControllerProvider(widget.deviceId).notifier)
              .refresh();
        }
      } else {
        final file = await FilePicker.platform.saveFile(
          fileName: 'role-${DateTime.now().millisecondsSinceEpoch}.json',
          bytes: utf8.encode(document),
        );
        if (mounted && file != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('已导出')));
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('角色文件操作失败，请检查权限、版本和网络后重试')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => busy
      ? const Icon(Icons.hourglass_top, semanticLabel: "处理中")
      : Wrap(
          children: [
            for (final copy in [true, false])
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => run(copy),
                child: Text(copy ? '创建副本' : '导出'),
              ),
          ],
        );
}
