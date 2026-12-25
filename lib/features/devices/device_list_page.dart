import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/auth/legal_agreement.dart';
import 'package:thingconnect/features/auth/session_controller.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_card.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/devices/device_sharing.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

class DeviceListPage extends ConsumerStatefulWidget {
  const DeviceListPage({super.key});

  @override
  ConsumerState<DeviceListPage> createState() => _DeviceListState();
}

class _DeviceListState extends ConsumerState<DeviceListPage> {
  int _tab = 0;
  bool _claiming = false;
  Future<void> _scan() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    try {
      await scanShare(context, ref, (id) => _openBindPage(context, ref, id));
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deviceListControllerProvider);
    final controller = ref.read(deviceListControllerProvider.notifier);
    final count = state.devices?.length;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        titleTextStyle: const TextStyle(
          fontSize: 14,
          color: Color(0xff191919),
          fontWeight: FontWeight.w500,
        ),
        centerTitle: true,
        title: Text(
          _tab == 0 ? '小钛' : '我的',
          key: const Key('device-page-brand'),
        ),
      ),
      bottomNavigationBar: Material(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (final item in [(0, 'devices', '设备'), (1, 'account', '我的')])
                Expanded(
                  child: Semantics(
                    selected: _tab == item.$1,
                    button: true,
                    child: InkWell(
                      onTap: () => setState(() => _tab = item.$1),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 49),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/wechat/${item.$2}${_tab == item.$1 ? '-active' : ''}.png',
                              width: 26,
                              height: 26,
                            ),
                            Text(
                              item.$3,
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.4,
                                color: _tab == item.$1
                                    ? const Color(0xff07b75b)
                                    : const Color(0xff939b96),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _tab,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  '我的设备',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (count != null)
                                  Text(
                                    '（$count 台）',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.muted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '扫一扫',
                            onPressed:
                                _claiming ||
                                    state.isLoading ||
                                    state.isRefreshing
                                ? null
                                : _scan,
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xfff2f2f2),
                              minimumSize: const Size.square(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            icon: const Icon(Icons.qr_code_scanner, size: 19),
                          ),
                          const SizedBox(width: 5),
                          FilledButton.icon(
                            key: const Key('device-header-actions'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: state.isCheckingQuota
                                ? null
                                : () => _openBindPage(context, ref),
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(
                              state.isCheckingQuota ? '检查额度…' : '添加设备',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (state.isLoading || state.isRefreshing)
                        const Text(
                          '正在更新设备…',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      Expanded(
                        child: _DeviceListContent(
                          state: state,
                          onRefresh: controller.load,
                          onRetry: controller.retryFailed,
                          onRename: (device) => _rename(context, ref, device),
                          onReset: (device) => _reset(context, ref, device),
                          onLive: (device) => context.push<void>(
                            AppRoutes.liveDevicePath(device.deviceId),
                            extra: device,
                          ),
                          onAgents: (device) async {
                            if (device.shared) {
                              final name = state
                                  .agentRoleSummaries[device.deviceId]
                                  ?.roleName;
                              await openDevicePage<void>(
                                context,
                                Scaffold(
                                  appBar: AppBar(title: const Text('AI 角色')),
                                  body: ListView(
                                    padding: const EdgeInsets.all(14),
                                    children: [
                                      Text(
                                        device.displayName,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      AppSurface(
                                        shadow: null,
                                        padding: EdgeInsets.zero,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            const Padding(
                                              padding: EdgeInsets.all(14),
                                              child: Text('当前使用的角色'),
                                            ),
                                            const Divider(height: 1),
                                            ListTile(
                                              title: Text(
                                                name == null || name.isEmpty
                                                    ? '当前角色暂不可用'
                                                    : name,
                                              ),
                                              trailing:
                                                  name == null || name.isEmpty
                                                  ? null
                                                  : const Text(
                                                      '✓ 使用中',
                                                      style: TextStyle(
                                                        color: Color(
                                                          0xff078544,
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              return;
                            }
                            await context.push<void>(
                              AppRoutes.agentDevicePath(device.deviceId),
                              extra: device,
                            );
                            if (context.mounted) await controller.load();
                          },
                          onContacts: (device) => context.push<void>(
                            AppRoutes.contactDevicePath(device.deviceId),
                          ),
                          onGroupTalk: (device) =>
                              _openGroupTalk(context, ref, device),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_tab == 0)
              const SizedBox.shrink()
            else
              _Profile(onSignOut: () => _signOut(context, ref)),
          ],
        ),
      ),
    );
  }

  Future<void> _openBindPage(
    BuildContext context,
    WidgetRef ref, [
    String? scanned,
  ]) async {
    final controller = ref.read(deviceListControllerProvider.notifier);
    final quota = await controller.checkQuota();
    if (!context.mounted || _tab != 0) {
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

    final bound = await context.push<bool>(
      AppRoutes.bindDevice,
      extra: scanned,
    );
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
    final saved = await showModalBottomSheet<bool>(
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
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
      title: device.shared ? '退出分享' : '解绑设备',
      message: device.shared
          ? '退出后需要新的分享二维码才能重新访问设备。'
          : '设备将从当前账号移除，联系人和相关配置也会被清理。之后需要重新绑定才能使用。',
      confirmLabel: device.shared ? '退出' : '解绑',
      destructive: true,
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    final controller = ref.read(deviceListControllerProvider.notifier);
    if (device.shared && (device.shareId ?? '').isEmpty) {
      AppSnackbar.showError(context, '分享信息缺失，请刷新列表后重试');
      return;
    }
    if (device.shareId case final id?) {
      try {
        await ref.read(deviceServicesProvider).removeShare(id, received: true);
        if (context.mounted) await controller.afterLeavingShare(id);
      } catch (e) {
        if (context.mounted) {
          AppSnackbar.showError(context, operationFailure(e));
        }
      }
      return;
    }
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
      message: '设备绑定和已保存的设置会保留。',
      confirmLabel: '退出登录',
    );
    if (!confirmed || !context.mounted) {
      return;
    }
    await ref.read(sessionControllerProvider.notifier).signOut();
  }
}

class _Profile extends ConsumerWidget {
  const _Profile({required this.onSignOut});
  Widget _profileLink(String label, VoidCallback? action) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 52,
    title: Text(label, style: const TextStyle(fontSize: 14)),
    enabled: action != null,
    trailing: const Icon(
      Icons.chevron_right,
      size: 18,
      color: Color(0xff89938d),
    ),
    onTap: action,
  );
  final VoidCallback onSignOut;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(currentAccountProvider);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        AppSurface(
          shadow: null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            horizontalTitleGap: 12,
            minVerticalPadding: 0,
            minTileHeight: 44,
            leading: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xffe5f7ed),
                borderRadius: BorderRadius.circular(14),
              ),
              child: SvgPicture.string(
                deviceRobotSvg,
                width: 30,
                height: 30,
                colorFilter: const ColorFilter.mode(
                  Color(0xff079b50),
                  BlendMode.srcIn,
                ),
              ),
            ),
            title: const Text(
              '我的账号',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            subtitleTextStyle: const TextStyle(
              fontSize: 13,
              color: Color(0xff758078),
            ),
            subtitle: account.when(
              loading: () => const Text('正在加载…'),
              data: (value) => Text(
                value.phone
                    ? value.value.replaceFirst(
                        RegExp(r'^\+86(?=1[3-9]\d{9}$)'),
                        '',
                      )
                    : value.value,
              ),
              error: (_, _) => const Text('账号信息暂不可用'),
            ),
            trailing: account.hasError
                ? TextButton(
                    onPressed: () => ref.invalidate(currentAccountProvider),
                    child: const Text('重试'),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),
        AppSurface(
          shadow: null,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 14),
          child: Column(
            children: [
              _profileLink(
                '全部 AI 识别记录',
                () =>
                    openDevicePage<void>(context, const ActivityPage.records()),
              ),
              const Divider(height: 1),
              _profileLink(
                '修改密码',
                account.hasValue
                    ? () => context.push<void>(AppRoutes.changePassword)
                    : null,
              ),
              for (final link in const [
                AgreementLink(
                  label: '用户协议',
                  assetPath: 'assets/legal/terms_of_service_v1.md',
                ),
                AgreementLink(
                  label: '隐私政策',
                  assetPath: 'assets/legal/privacy_policy_v1.md',
                ),
              ]) ...[
                const Divider(height: 1),
                _profileLink(link.label, () => link.showAgreement(context)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xfffff0f0),
            foregroundColor: AppColors.danger,
          ),
          onPressed: onSignOut,
          child: const Text('退出登录'),
        ),
      ],
    );
  }
}

class _DeviceListContent extends StatelessWidget {
  const _DeviceListContent({
    required this.state,
    required this.onRefresh,
    required this.onRetry,
    required this.onRename,
    required this.onReset,
    required this.onLive,
    required this.onAgents,
    required this.onContacts,
    required this.onGroupTalk,
  });

  final DeviceListState state;
  final Future<bool> Function() onRefresh;
  final Future<bool> Function() onRetry;
  final ValueChanged<DeviceSummary> onRename;
  final ValueChanged<DeviceSummary> onReset;
  final ValueChanged<DeviceSummary> onLive;
  final ValueChanged<DeviceSummary> onAgents;
  final ValueChanged<DeviceSummary> onContacts;
  final ValueChanged<DeviceSummary> onGroupTalk;

  @override
  Widget build(BuildContext context) {
    if (state.isLoading && !state.hasLoaded) {
      return const SizedBox.shrink();
    }
    if (!state.hasLoaded) {
      return AppErrorView(
        message: state.errorMessage ?? '设备列表加载失败',
        onRetry: onRetry,
      );
    }
    final devices = state.devices!;
    if (devices.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (state.refreshErrorMessage case final message?)
              _RefreshErrorBanner(message: message, onRetry: onRetry)
            else if (!state.isLoading && !state.isRefreshing)
              const AppSurface(
                padding: EdgeInsets.symmetric(vertical: 24, horizontal: 8),
                child: Text(
                  '添加第一台设备，开始使用小钛',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = AppSpacing.sm;
          final useTwoColumns = constraints.maxWidth >= 720;
          final cardWidth = useTwoColumns
              ? (constraints.maxWidth - gap) / 2
              : constraints.maxWidth;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 16),
            children: <Widget>[
              if (state.refreshErrorMessage case final message?) ...<Widget>[
                _RefreshErrorBanner(message: message, onRetry: onRetry),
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
                          recognition: state.recognition[device.deviceId],
                          onRecognition: () async {
                            await openDevicePage<void>(
                              context,
                              RecognitionPage(
                                device.deviceId,
                                shared: device.shared,
                              ),
                            );
                            if (context.mounted) await onRefresh();
                          },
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

  bool get _dirty => _nameController.text != widget.device.deviceName;
  Future<void> _cancel() async {
    if (_isSaving) return;
    if (_dirty &&
        !await showAppConfirmDialog(
          context,
          title: '放弃修改？',
          message: '关闭后将丢失未保存的修改。',
          cancelLabel: '继续编辑',
          confirmLabel: '放弃修改',
          destructive: true,
        )) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    if (_isSaving) return;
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
      canPop: !_isSaving && !_dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _cancel();
      },
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                widget.device.deviceName.isEmpty ? '设置设备名称' : '修改设备名称',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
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
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 112,
                    height: 44,
                    child: OutlinedButton(
                      onPressed: _isSaving ? null : _cancel,
                      child: const Text('取消'),
                    ),
                  ),
                  SizedBox(
                    width: 112,
                    height: 44,
                    child: FilledButton(
                      onPressed: _isSaving ? null : _save,
                      child: Text(_isSaving ? '保存中…' : '保存名称'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
