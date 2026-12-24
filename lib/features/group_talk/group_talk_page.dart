import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_error_view.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_controller.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

class GroupTalkPage extends ConsumerStatefulWidget {
  const GroupTalkPage({required this.deviceId, this.device, super.key});

  final String deviceId;
  final DeviceSummary? device;

  @override
  ConsumerState<GroupTalkPage> createState() => _GroupTalkPageState();
}

class _GroupTalkPageState extends ConsumerState<GroupTalkPage> {
  late final GroupTalkPageArgs _providerArgs;
  late final TextEditingController _createPasswordController;
  late final TextEditingController _roomCodeController;
  late final TextEditingController _joinPasswordController;
  var _usePassword = false;
  bool _join = false;

  @override
  void initState() {
    super.initState();
    _providerArgs = GroupTalkPageArgs(
      deviceId: widget.deviceId,
      initialDevice: widget.device,
    );
    _createPasswordController = TextEditingController();
    _roomCodeController = TextEditingController();
    _joinPasswordController = TextEditingController();
  }

  @override
  void dispose() {
    _createPasswordController.dispose();
    _roomCodeController.dispose();
    _joinPasswordController.dispose();
    super.dispose();
  }

  TextStyle? _inputTextStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColors.inkSoft,
      fontSize: 14,
      fontWeight: FontWeight.w400,
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String labelText,
    required String hintText,
  }) {
    return InputDecoration(
      label: Text(labelText, softWrap: true),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: hintText,
      labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: AppColors.muted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: AppColors.subtle,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(groupTalkControllerProvider(_providerArgs));
    final controller = ref.read(
      groupTalkControllerProvider(_providerArgs).notifier,
    );
    final device = state.device ?? widget.device;
    final canRefresh =
        !state.isLoading && !state.isRefreshing && !state.isSubmitting;

    return PopScope(
      canPop: !state.isSubmitting,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('多人对讲'),
          actions: <Widget>[
            IconButton(
              key: const Key('group-talk-refresh-action'),
              tooltip: '刷新房间状态',
              onPressed: canRefresh
                  ? (state.hasSnapshot
                        ? controller.refreshSnapshot
                        : controller.load)
                  : null,
              icon: state.isRefreshing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _buildBody(context, state, controller, device),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    GroupTalkPageState state,
    GroupTalkController controller,
    DeviceSummary? device,
  ) {
    if (!state.hasSnapshot && state.loadErrorMessage != null) {
      return AppErrorView(
        message: state.loadErrorMessage!,
        onRetry: controller.load,
      );
    }

    return ListView(
      key: const Key('group-talk-page'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      children: <Widget>[
        Text(
          device?.displayName ?? '正在加载设备…',
          key: const Key('group-talk-device-name'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.inkSoft,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          '设备 ID：${widget.deviceId}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.subtle,
            fontFamily: 'monospace',
            fontSize: 12,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (state.isLoading && !state.hasSnapshot)
          const AppSurface(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          )
        else ...<Widget>[
          if (state.actionErrorMessage case final message?) ...<Widget>[
            AppInlineNotice(message: message, tone: AppStatusTone.danger),
            const SizedBox(height: AppSpacing.md),
          ],
          if (state.successMessage case final message?) ...<Widget>[
            AppInlineNotice(message: message, tone: AppStatusTone.success),
            const SizedBox(height: AppSpacing.md),
          ],
          if (state.syncWarningMessage case final message?) ...<Widget>[
            AppInlineNotice(message: message, tone: AppStatusTone.warning),
            const SizedBox(height: AppSpacing.md),
          ],
          if (state.snapshot case final snapshot?)
            AbsorbPointer(
              absorbing: state.isSubmitting,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: state.isSubmitting ? 0.72 : 1,
                child: snapshot.wantsToJoin
                    ? _buildCurrentRoom(
                        context,
                        state,
                        controller,
                        snapshot,
                        device,
                      )
                    : _buildAvailableActions(context, state, controller),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildCurrentRoom(
    BuildContext context,
    GroupTalkPageState state,
    GroupTalkController controller,
    GroupTalkSnapshot snapshot,
    DeviceSummary? device,
  ) {
    final onlineLabel = state.isSnapshotVerified
        ? (snapshot.online ? '在线' : '离线')
        : '状态待更新';
    final onlineTone = state.isSnapshotVerified && snapshot.online
        ? AppStatusTone.success
        : AppStatusTone.neutral;
    final onlineCount = state.isSnapshotVerified && snapshot.onlineCount != null
        ? '${snapshot.onlineCount} 人在线'
        : '待更新';
    final passwordLabel = switch (snapshot.passwordSet) {
      true => '已设置房间密码',
      false => '无密码房间',
      null => '密码状态待更新',
    };
    final displayedState = state.isSnapshotVerified
        ? snapshot.state
        : GroupTalkRoomState.unknown;

    return AppSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '当前房间',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: AppColors.inkSoft),
                ),
              ),
              AppStatusBadge(
                key: const Key('group-talk-device-online-status'),
                label: onlineLabel,
                tone: onlineTone,
                showDot: state.isSnapshotVerified,
                fontSize: 12,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            device?.displayName ?? widget.deviceId,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(AppRadii.card),
            ),
            child: Column(
              children: <Widget>[
                Text('房间号', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: AppSpacing.xs),
                SelectableText(
                  snapshot.roomCode ?? '待更新',
                  key: const Key('group-talk-room-code'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.inkSoft,
                    fontSize: 18,
                    fontFamily: 'monospace',
                    letterSpacing: 3,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  passwordLabel,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final useColumn =
                  constraints.maxWidth < 360 ||
                  MediaQuery.textScalerOf(context).scale(1) >= 1.6;
              final status = AppStatusBadge(
                key: const Key('group-talk-room-state'),
                label: displayedState.label,
                tone: displayedState == GroupTalkRoomState.joined
                    ? AppStatusTone.success
                    : AppStatusTone.info,
                fontSize: 12,
              );
              final count = Text(
                onlineCount,
                key: const Key('group-talk-online-count'),
                style: Theme.of(context).textTheme.bodySmall,
              );
              if (useColumn) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    status,
                    const SizedBox(height: AppSpacing.xs),
                    count,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: status),
                  const SizedBox(width: AppSpacing.sm),
                  count,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            displayedState.helpText,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          const AppInlineNotice(
            message: '手机不加入房间；设备默认收听，并通过设备实体说话键发言。',
            tone: AppStatusTone.neutral,
          ),
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            key: const Key('group-talk-leave-action'),
            onPressed: state.isSubmitting
                ? null
                : () => _confirmLeave(context, controller, snapshot, device),
            icon: state.command == GroupTalkCommand.leave
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded),
            label: Text(
              state.command == GroupTalkCommand.leave ? '正在退出…' : '退出房间',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvailableActions(
    BuildContext context,
    GroupTalkPageState state,
    GroupTalkController controller,
  ) {
    final snapshot = state.snapshot!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (snapshot.state == GroupTalkRoomState.roomClosed) ...<Widget>[
          const AppInlineNotice(
            message: '房间已解散，可新建或加入其他房间。',
            tone: AppStatusTone.warning,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        AppSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    for (final join in [false, true])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: TextButton(
                            key: Key(
                              join ? 'room-join-tab' : 'room-create-tab',
                            ),
                            style: TextButton.styleFrom(
                              disabledBackgroundColor: _join == join
                                  ? Colors.white
                                  : null,
                              backgroundColor: _join == join
                                  ? Colors.white
                                  : Colors.transparent,
                              foregroundColor: AppColors.ink,
                            ),
                            onPressed: state.isSubmitting || _join == join
                                ? null
                                : () => setState(() {
                                    _join = join;
                                    _createPasswordController.clear();
                                    _joinPasswordController.clear();
                                  }),
                            child: Text(
                              join ? '加入房间' : '创建房间',
                              style: TextStyle(
                                color: _join == join
                                    ? AppColors.primary
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (!_join) ...[
                SwitchListTile.adaptive(
                  key: const Key('group-talk-create-password-toggle'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '设置房间密码',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: AppColors.inkSoft),
                  ),
                  value: _usePassword,
                  onChanged: state.isSubmitting
                      ? null
                      : (value) {
                          setState(() {
                            _usePassword = value;
                            if (!value) {
                              _createPasswordController.clear();
                            }
                          });
                        },
                ),
                if (_usePassword) ...<Widget>[
                  const SizedBox(height: AppSpacing.xs),
                  TextField(
                    key: const Key('group-talk-create-password-field'),
                    controller: _createPasswordController,
                    style: _inputTextStyle(context),
                    enabled: !state.isSubmitting,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const <String>[AutofillHints.newPassword],
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    decoration: _inputDecoration(
                      context,
                      labelText: '4 位密码',
                      hintText: '输入 4 位数字',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  key: const Key('group-talk-create-action'),
                  onPressed: state.isSubmitting
                      ? null
                      : () => _createRoom(controller),
                  child: Text(
                    state.command == GroupTalkCommand.create ? '正在创建…' : '创建房间',
                  ),
                ),
              ] else ...[
                TextField(
                  key: const Key('group-talk-room-code-field'),
                  controller: _roomCodeController,
                  style: _inputTextStyle(context),
                  enabled: !state.isSubmitting,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: _inputDecoration(
                    context,
                    labelText: '6 位房间号',
                    hintText: '输入 6 位房间号',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('group-talk-join-password-field'),
                  controller: _joinPasswordController,
                  style: _inputTextStyle(context),
                  enabled: !state.isSubmitting,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: _inputDecoration(
                    context,
                    labelText: '4 位密码（无密码则留空）',
                    hintText: '无密码可留空',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  key: const Key('group-talk-join-action'),
                  onPressed: state.isSubmitting
                      ? null
                      : () => _joinRoom(controller),
                  child: Text(
                    state.command == GroupTalkCommand.join ? '正在加入…' : '加入房间',
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('加入后设备默认收听，按住设备上的说话键发言。'),
      ],
    );
  }

  Future<void> _createRoom(GroupTalkController controller) async {
    FocusScope.of(context).unfocus();
    final succeeded = await controller.createRoom(
      usePassword: _usePassword,
      password: _createPasswordController.text,
    );
    if (succeeded && mounted) {
      _createPasswordController.clear();
    }
  }

  Future<void> _joinRoom(GroupTalkController controller) async {
    FocusScope.of(context).unfocus();
    final succeeded = await controller.joinRoom(
      roomCode: _roomCodeController.text,
      password: _joinPasswordController.text,
    );
    if (succeeded && mounted) {
      _joinPasswordController.clear();
    }
  }

  Future<void> _confirmLeave(
    BuildContext context,
    GroupTalkController controller,
    GroupTalkSnapshot snapshot,
    DeviceSummary? device,
  ) async {
    final target = controller.captureLeaveTarget();
    if (target == null) {
      await controller.refreshSnapshot();
      return;
    }
    final confirmed = await showAppConfirmDialog(
      context,
      title: '退出房间',
      message:
          '设备“${device?.displayName ?? widget.deviceId}”将退出房间 ${snapshot.roomCode ?? '待更新'}。退出后可再次通过房间号加入。',
      confirmLabel: '退出房间',
      destructive: true,
    );
    if (confirmed && mounted) {
      await controller.leaveRoom(target);
    }
  }
}
