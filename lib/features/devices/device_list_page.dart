import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_brand.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_empty_view.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/auth/session_controller.dart';
import 'package:thingconnect/features/devices/device_card.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

class DeviceListPage extends ConsumerWidget {
  const DeviceListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(deviceListControllerProvider);
    final controller = ref.read(deviceListControllerProvider.notifier);
    final count = state.devices?.length;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AppBrand(
                            key: Key('device-page-brand'),
                            markSize: 32,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Row(
                        key: const Key('device-header-actions'),
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton.outlined(
                            tooltip: '刷新设备',
                            onPressed: state.isLoading || state.isRefreshing
                                ? null
                                : controller.load,
                            icon: state.isRefreshing
                                ? const SizedBox.square(
                                    dimension: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 19),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          _AccountActions(
                            onSignOut: () => _signOut(context, ref),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppPageHeader(
                    title: '我的设备',
                    subtitle: '查看设备状态，进入实时画面与语音对讲',
                    count: count,
                    showSubtitle: false,
                    titleStyle: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(fontSize: 18),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Expanded(
                    child: _DeviceListContent(
                      state: state,
                      onRefresh: controller.load,
                      onRename: (device) => _rename(context, ref, device),
                      onReset: (device) => _reset(context, ref, device),
                      onLive: (device) => context.push<void>(
                        AppRoutes.liveDevicePath(device.deviceId),
                        extra: device,
                      ),
                      onAgents: (device) => context.push<void>(
                        AppRoutes.agentDevicePath(device.deviceId),
                        extra: device,
                      ),
                      onContacts: (device) => context.push<void>(
                        AppRoutes.contactDevicePath(device.deviceId),
                      ),
                      onGroupTalk: (device) =>
                          _openGroupTalk(context, ref, device),
                      onAdd: () => _openBindPage(context, ref),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: state.devices?.isEmpty == true
          ? null
          : FloatingActionButton.extended(
              onPressed: state.isCheckingQuota
                  ? null
                  : () => _openBindPage(context, ref),
              icon: state.isCheckingQuota
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.add_rounded),
              label: Text(state.isCheckingQuota ? '检查额度...' : '添加设备'),
            ),
    );
  }

  Future<void> _openBindPage(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(deviceListControllerProvider.notifier);
    final quota = await controller.checkQuota();
    if (!context.mounted) {
      return;
    }
    if (quota == null) {
      final message = ref.read(deviceListControllerProvider).actionErrorMessage;
      AppSnackbar.showError(context, message ?? '设备额度加载失败，请重试');
      return;
    }
    if (!quota.hasCapacity) {
      AppSnackbar.showError(context, '设备额度已用尽，请联系管理员申请扩容');
      return;
    }

    final bound = await context.push<bool>(AppRoutes.bindDevice);
    if (bound == true) {
      await controller.refreshAfterMutation();
      if (context.mounted) {
        AppSnackbar.showMessage(context, '设备绑定成功');
      }
    }
  }

  Future<void> _openGroupTalk(
    BuildContext context,
    WidgetRef ref,
    DeviceSummary device,
  ) async {
    await context.push<void>(
      AppRoutes.groupTalkDevicePath(device.deviceId),
      extra: device,
    );
    if (context.mounted) {
      await ref
          .read(deviceListControllerProvider.notifier)
          .refreshGroupTalkSummary(device.deviceId);
    }
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    DeviceSummary device,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _RenameDeviceDialog(
        device: device,
        controller: ref.read(deviceListControllerProvider.notifier),
      ),
    );
    if (saved == true && context.mounted) {
      AppSnackbar.showMessage(context, '设备名称已保存');
    }
  }

  Future<void> _reset(
    BuildContext context,
    WidgetRef ref,
    DeviceSummary device,
  ) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '解绑设备',
      message: '设备将从当前账号移除，联系人和相关配置也会被清理。之后需要重新绑定才能使用。',
      confirmLabel: '解绑',
      destructive: true,
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    final controller = ref.read(deviceListControllerProvider.notifier);
    final succeeded = await controller.resetDevice(device);
    if (!context.mounted) {
      return;
    }
    if (succeeded) {
      AppSnackbar.showMessage(context, '设备已重置');
    } else {
      final message = ref.read(deviceListControllerProvider).actionErrorMessage;
      AppSnackbar.showError(context, message ?? '重置失败，请稍后重试');
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '确定退出登录',
      message: '退出后需要重新登录才能继续管理设备。',
      confirmLabel: '退出登录',
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    await ref.read(sessionControllerProvider.notifier).signOut();
  }
}

class _AccountActions extends StatelessWidget {
  const _AccountActions({required this.onSignOut});

  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '退出登录',
      child: IconButton.outlined(
        tooltip: '退出登录',
        onPressed: onSignOut,
        icon: const Icon(Icons.logout_rounded, size: 19),
      ),
    );
  }
}

class _DeviceListContent extends StatelessWidget {
  const _DeviceListContent({
    required this.state,
    required this.onRefresh,
    required this.onRename,
    required this.onReset,
    required this.onLive,
    required this.onAgents,
    required this.onContacts,
    required this.onGroupTalk,
    required this.onAdd,
  });

  final DeviceListState state;
  final Future<bool> Function() onRefresh;
  final ValueChanged<DeviceSummary> onRename;
  final ValueChanged<DeviceSummary> onReset;
  final ValueChanged<DeviceSummary> onLive;
  final ValueChanged<DeviceSummary> onAgents;
  final ValueChanged<DeviceSummary> onContacts;
  final ValueChanged<DeviceSummary> onGroupTalk;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && !state.hasLoaded) {
      return const _DeviceLoadingView();
    }
    if (!state.hasLoaded) {
      return AppErrorView(
        message: state.errorMessage ?? '设备列表加载失败',
        onRetry: onRefresh,
      );
    }
    final devices = state.devices!;
    if (devices.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: <Widget>[
              SizedBox(
                height: constraints.maxHeight,
                child: AppEmptyView(
                  title: '还没有设备',
                  description: '添加第一台设备，即可查看实时画面并进行语音对讲。',
                  icon: Icons.devices_other_outlined,
                  action: FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('添加设备'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = AppSpacing.md;
          final useTwoColumns = constraints.maxWidth >= 720;
          final cardWidth = useTwoColumns
              ? (constraints.maxWidth - gap) / 2
              : constraints.maxWidth;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 104),
            children: <Widget>[
              if (state.refreshErrorMessage case final message?) ...<Widget>[
                _RefreshErrorBanner(message: message, onRetry: onRefresh),
                const SizedBox(height: AppSpacing.md),
              ],
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: devices
                    .map(
                      (device) => SizedBox(
                        width: cardWidth,
                        child: DeviceCard(
                          key: ValueKey<String>(device.deviceId),
                          device: device,
                          isBusy: state.mutatingDeviceId == device.deviceId,
                          onRename: () => onRename(device),
                          onReset: () => onReset(device),
                          onLive: () => onLive(device),
                          onAgents: () => onAgents(device),
                          onContacts: () => onContacts(device),
                          agentRoleSummary:
                              state.agentRoleSummaries[device.deviceId] ??
                              const AgentRoleCardSummary.loading(),
                          groupTalkSummary:
                              state.groupTalkSummaries[device.deviceId] ??
                              const GroupTalkCardSummary.loading(),
                          onGroupTalk: () => onGroupTalk(device),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RefreshErrorBanner extends StatelessWidget {
  const _RefreshErrorBanner({required this.message, required this.onRetry});

  final String message;
  final Future<bool> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return AppInlineNotice(
      message: message,
      tone: AppStatusTone.danger,
      action: TextButton(onPressed: onRetry, child: const Text('重试')),
    );
  }
}

class _DeviceLoadingView extends StatelessWidget {
  const _DeviceLoadingView();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      itemCount: 2,
      separatorBuilder: (context, index) =>
          const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) => const AppSurface(
        padding: EdgeInsets.zero,
        child: SizedBox(
          height: 180,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
    );
  }
}

class _RenameDeviceDialog extends StatefulWidget {
  const _RenameDeviceDialog({required this.device, required this.controller});

  final DeviceSummary device;
  final DeviceListController controller;

  @override
  State<_RenameDeviceDialog> createState() => _RenameDeviceDialogState();
}

class _RenameDeviceDialogState extends State<_RenameDeviceDialog> {
  late final TextEditingController _nameController;
  var _isSaving = false;
  String? _errorMessage;

  int get _characterCount => _nameController.text.runes.length;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.device.deviceName)
      ..addListener(_onNameChanged);
  }

  void _onNameChanged() {
    setState(() => _errorMessage = null);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_onNameChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = '请输入设备名称');
      return;
    }
    if (name.runes.length > 13) {
      setState(() => _errorMessage = '设备名称最多 13 个字符');
      return;
    }
    setState(() => _isSaving = true);
    final succeeded = await widget.controller.renameDevice(widget.device, name);
    if (!mounted) {
      return;
    }
    if (succeeded) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isSaving = false;
      _errorMessage = widget.controller.actionErrorMessage ?? '保存失败';
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = _characterCount;
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        title: const Text('设置设备名称'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                '最多 13 个字符，用于设备列表显示。',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _nameController,
                autofocus: true,
                enabled: !_isSaving,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: '设备名称',
                  hintText: '例如：客厅学习机',
                  errorText: _errorMessage,
                ),
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.device.deviceId,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.subtle,
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    '$count / 13',
                    style: TextStyle(
                      color: count > 13 ? AppColors.danger : AppColors.subtle,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: <Widget>[
          SizedBox(
            width: 112,
            height: 44,
            child: OutlinedButton(
              onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
          ),
          SizedBox(
            width: 112,
            height: 44,
            child: FilledButton(
              onPressed: _isSaving ? null : _save,
              child: Text(_isSaving ? '保存中...' : '保存'),
            ),
          ),
        ],
      ),
    );
  }
}
