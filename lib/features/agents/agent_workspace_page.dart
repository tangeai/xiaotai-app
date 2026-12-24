import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_empty_view.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_editor_page.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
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

            final list = _AgentRoleList(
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
              Text(
                '我的角色（${filtered.length}）',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('agent-search-field'),
                onChanged: onSearch,
                decoration: const InputDecoration(
                  hintText: '搜索角色名称或描述',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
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
                        leading: const CircleAvatar(
                          child: Icon(Icons.smart_toy_outlined),
                        ),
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
                        subtitle: Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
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
