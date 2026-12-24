import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/contacts/contact_controller.dart';
import 'package:thingconnect/features/contacts/contact_models.dart';

class ContactPage extends ConsumerStatefulWidget {
  const ContactPage({required this.initialDeviceId, super.key});

  final String initialDeviceId;

  @override
  ConsumerState<ContactPage> createState() => _ContactPageState();
}

class _ContactPageState extends ConsumerState<ContactPage> {
  String _query = '';
  String _source = '全部';
  late final TextEditingController _targetController;

  @override
  void initState() {
    super.initState();
    _targetController = TextEditingController();
  }

  @override
  void dispose() {
    _targetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = contactControllerProvider(widget.initialDeviceId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    return Scaffold(
      appBar: AppBar(
        actions: <Widget>[
          if (!state.guest)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: state.owner && !state.isMutating
                  ? () => _showAddContactSheet(controller)
                  : null,
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: const Text('添加'),
            ),
          IconButton(
            tooltip: '刷新联系人',
            onPressed: state.isRefreshing ? null : controller.refresh,
            icon: state.isRefreshing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: RefreshIndicator(
              onRefresh: controller.refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: <Widget>[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          AppPageHeader(
                            title: '设备联系人',
                            subtitle: '管理可与当前设备建立连接的设备和 VoIP 联系人',
                            titleStyle: Theme.of(
                              context,
                            ).textTheme.titleLarge?.copyWith(fontSize: 18),
                            subtitleStyle: Theme.of(
                              context,
                            ).textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          _DeviceSelector(
                            state: state,
                            onChanged: controller.selectDevice,
                            onRetry: controller.refresh,
                          ),
                        ],
                      ),
                    ),
                  ),
                  ..._contactSlivers(state, controller),
                  if (state.owner) ..._pendingSlivers(state, controller),
                  const SliverToBoxAdapter(child: SizedBox(height: 48)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _pendingSlivers(
    ContactState state,
    ContactController controller,
  ) {
    final pending = state.pendingContacts;
    if (!state.isLoadingPending &&
        state.pendingError == null &&
        (pending?.isEmpty ?? true)) {
      return const <Widget>[];
    }
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 10),
        sliver: SliverToBoxAdapter(
          child: AppSectionHeader(
            title: '待审批',
            count: pending?.length,
            description: '来自其他设备的联系人申请',
          ),
        ),
      ),
      if (pending == null && state.isLoadingPending)
        const SliverToBoxAdapter(child: _SectionLoading())
      else if (state.pendingError case final message?)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: _InlineError(
              message: message,
              onRetry: controller.loadPending,
            ),
          ),
        )
      else if (pending?.isEmpty ?? true)
        const SliverToBoxAdapter(
          child: _SectionEmpty(
            icon: Icons.mark_email_read_outlined,
            message: '没有待审批的申请',
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: pending!.length,
            separatorBuilder: (context, index) =>
                const SizedBox(height: AppSpacing.xs),
            itemBuilder: (context, index) {
              final item = pending[index];
              return _PendingContactCard(
                pending: item,
                isBusy: state.mutationKey == 'pending:${item.id}',
                enabled: !state.isMutating,
                onAccept: () =>
                    _respond(controller, item, ContactResponseAction.accept),
                onReject: () =>
                    _respond(controller, item, ContactResponseAction.reject),
              );
            },
          ),
        ),
    ];
  }

  List<Widget> _contactSlivers(
    ContactState state,
    ContactController controller,
  ) {
    final contacts = state.contacts?.where((c) {
      final match = switch (_source) {
        '我的设备' => c.isAuto,
        '手动添加' => c.isManual,
        '微信授权' => c.isVoip,
        _ => true,
      };
      return match &&
          '${c.remark} ${c.deviceId}'.toLowerCase().contains(_query);
    }).toList();
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 28, 16, 10),
        sliver: SliverToBoxAdapter(
          child: AppSectionHeader(
            title: '联系人',
            count: contacts?.length,
            description: '同账号设备会自动关联，跨账号联系人需要审批',
            titleStyle: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontSize: 14),
          ),
        ),
      ),
      if (state.contacts?.isNotEmpty ?? false)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '搜索名称或设备 ID',
                  ),
                  onChanged: (s) =>
                      setState(() => _query = s.trim().toLowerCase()),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final name in ['全部', '我的设备', '手动添加', '微信授权'])
                      ChoiceChip(
                        showCheckmark: false,
                        label: Text(name),
                        selected: _source == name,
                        onSelected: (_) => setState(() => _source = name),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      if (contacts == null && state.isLoadingContacts)
        const SliverToBoxAdapter(child: _SectionLoading())
      else if (state.contactsError case final message?)
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverToBoxAdapter(
            child: _InlineError(
              message: message,
              onRetry: controller.loadContacts,
            ),
          ),
        )
      else if (contacts?.isEmpty ?? true)
        SliverToBoxAdapter(
          child: _SectionEmpty(
            icon: Icons.people_outline_rounded,
            message: (state.contacts?.isEmpty ?? true) ? '还没有联系人' : '没有匹配的联系人',
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.separated(
            itemCount: contacts!.length,
            separatorBuilder: (context, index) =>
                const SizedBox(height: AppSpacing.xs),
            itemBuilder: (context, index) {
              final contact = contacts[index];
              return _ContactCard(
                contact: contact,
                isBusy: state.mutationKey == 'contact:${contact.id}',
                enabled:
                    !state.isMutating &&
                    (state.owner || state.guest && !contact.isVoip),
                onEdit: () => _editRemark(controller, contact),
                onDelete: state.owner && contact.canDelete
                    ? () => _deleteContact(controller, contact)
                    : null,
              );
            },
          ),
        ),
    ];
  }

  Future<bool> _requestContact(ContactController controller) async {
    final result = await controller.requestContact(_targetController.text);
    if (!mounted) {
      return false;
    }
    if (result == null) {
      AppSnackbar.showError(context, controller.actionError ?? '发起申请失败');
      return false;
    }
    _targetController.clear();
    final message = result.status == ContactRequestStatus.accepted
        ? '已自动关联同账号设备'
        : '联系人申请已发送';
    AppSnackbar.showMessage(context, message);
    return true;
  }

  Future<void> _showAddContactSheet(ContactController controller) async {
    _targetController.clear();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        var isSubmitting = false;
        return StatefulBuilder(
          builder: (context, setSheetState) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SafeArea(
              top: false,
              child: _AddContactSheet(
                textController: _targetController,
                enabled: !isSubmitting,
                isSubmitting: isSubmitting,
                onSubmit: () async {
                  setSheetState(() => isSubmitting = true);
                  final succeeded = await _requestContact(controller);
                  if (!sheetContext.mounted) {
                    return;
                  }
                  if (succeeded) {
                    Navigator.of(sheetContext).pop();
                  } else {
                    setSheetState(() => isSubmitting = false);
                  }
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _respond(
    ContactController controller,
    PendingContact pending,
    ContactResponseAction action,
  ) async {
    final succeeded = await controller.respondToRequest(pending, action);
    if (!mounted) {
      return;
    }
    if (succeeded) {
      AppSnackbar.showMessage(
        context,
        action == ContactResponseAction.accept ? '已同意申请' : '已拒绝申请',
      );
    } else {
      AppSnackbar.showError(context, controller.actionError ?? '操作失败');
    }
  }

  Future<void> _editRemark(
    ContactController controller,
    Contact contact,
  ) async {
    final remark = await showDialog<String>(
      context: context,
      builder: (context) => _RemarkDialog(initialValue: contact.remark),
    );
    if (remark == null || !mounted) {
      return;
    }
    final succeeded = await controller.updateRemark(contact, remark);
    if (!mounted) {
      return;
    }
    if (succeeded) {
      AppSnackbar.showMessage(context, remark.isEmpty ? '备注已清除' : '备注已更新');
    } else {
      AppSnackbar.showError(context, controller.actionError ?? '修改失败');
    }
  }

  Future<void> _deleteContact(
    ContactController controller,
    Contact contact,
  ) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除该联系人？',
      message: '删除后双方将不再出现在联系人列表中，需要重新发起申请才能恢复。',
      confirmLabel: '确认删除',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    final succeeded = await controller.deleteContact(contact);
    if (!mounted) {
      return;
    }
    if (succeeded) {
      AppSnackbar.showMessage(context, '联系人已删除');
    } else {
      AppSnackbar.showError(context, controller.actionError ?? '删除失败');
    }
  }
}

class _DeviceSelector extends StatelessWidget {
  const _DeviceSelector({
    required this.state,
    required this.onChanged,
    required this.onRetry,
  });

  final ContactState state;
  final ValueChanged<String> onChanged;
  final Future<bool> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.devices == null && state.isLoadingDevices) {
      return const LinearProgressIndicator(minHeight: 2);
    }
    if (state.devicesError != null && state.devices == null) {
      return _InlineError(message: state.devicesError!, onRetry: onRetry);
    }
    final devices = state.devices ?? const [];
    if (devices.isEmpty) {
      return const _SectionEmpty(
        icon: Icons.devices_other_outlined,
        message: '当前账号没有可管理的设备',
      );
    }
    final selected = devices.firstWhere(
      (device) => device.deviceId == state.selectedDeviceId,
      orElse: () => devices.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '当前设备',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontSize: 14),
        ),
        const SizedBox(height: AppSpacing.xs),
        AppSurface(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: Row(
            children: <Widget>[
              const Icon(Icons.devices_other_outlined, color: AppColors.muted),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${selected.displayName} · ${selected.deviceId}',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: AppColors.muted),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              PopupMenuButton<String>(
                tooltip: '切换设备',
                enabled: !state.isMutating,
                icon: const Icon(Icons.unfold_more_rounded),
                onSelected: onChanged,
                itemBuilder: (context) => devices
                    .map(
                      (device) => PopupMenuItem<String>(
                        value: device.deviceId,
                        child: Text(
                          '${device.displayName} · ${device.deviceId}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddContactSheet extends StatelessWidget {
  const _AddContactSheet({
    required this.textController,
    required this.enabled,
    required this.isSubmitting,
    required this.onSubmit,
  });

  final TextEditingController textController;
  final bool enabled;
  final bool isSubmitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '添加联系人',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 5),
          Text(
            '输入对方设备 ID。同账号设备会直接关联，跨账号设备需要对方同意。',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xl),
          TextField(
            key: const Key('contact-target-field'),
            controller: textController,
            enabled: enabled,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => enabled ? onSubmit() : null,
            decoration: const InputDecoration(
              labelText: '设备 ID',
              hintText: '输入对方设备 ID',
              prefixIcon: Icon(Icons.person_add_alt_1_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            key: const Key('contact-request-button'),
            onPressed: enabled ? onSubmit : null,
            child: isSubmitting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('发送申请'),
          ),
        ],
      ),
    );
  }
}

class _PendingContactCard extends StatelessWidget {
  const _PendingContactCard({
    required this.pending,
    required this.isBusy,
    required this.enabled,
    required this.onAccept,
    required this.onReject,
  });

  final PendingContact pending;
  final bool isBusy;
  final bool enabled;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return AppSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: Row(
        children: <Widget>[
          const Icon(Icons.mark_email_unread_outlined, color: AppColors.muted),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  pending.initiatorDevice,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '申请添加 ${pending.targetDevice} 为联系人',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.subtle, fontSize: 12),
                ),
              ],
            ),
          ),
          if (isBusy)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...<Widget>[
            FilledButton.tonal(
              key: Key('contact-accept-${pending.id}'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: enabled ? onAccept : null,
              child: const Text('同意'),
            ),
            TextButton(
              key: Key('contact-reject-${pending.id}'),
              style: TextButton.styleFrom(foregroundColor: AppColors.muted),
              onPressed: enabled ? onReject : null,
              child: const Text('拒绝'),
            ),
          ],
        ],
      ),
    );
  }
}

enum _ContactMenuAction { edit, delete }

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.isBusy,
    required this.enabled,
    required this.onEdit,
    required this.onDelete,
  });

  final Contact contact;
  final bool isBusy;
  final bool enabled;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final isVoip = contact.isVoip;
    final displayName = contact.remark.trim().isNotEmpty
        ? contact.remark.trim()
        : isVoip
        ? '微信联系人'
        : '未命名联系人';
    return AppSurface(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: Row(
        children: <Widget>[
          _ContactAvatar(contact: contact),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              children: <Widget>[
                Row(
                  key: Key('contact-name-row-${contact.id}'),
                  children: <Widget>[
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(color: AppColors.muted),
                            ),
                          ),
                          if (contact.isAuto)
                            const _ContactBadge(
                              label: '同账号',
                              color: AppColors.muted,
                              background: AppColors.surfaceMuted,
                              border: AppColors.line,
                            ),
                          if (isVoip)
                            const _ContactBadge(
                              label: 'VoIP',
                              color: AppColors.info,
                              background: AppColors.infoSoft,
                              border: Color(0xFFD7E3F0),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    if (isBusy)
                      const SizedBox(
                        width: 32,
                        height: 28,
                        child: Center(
                          child: SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      )
                    else
                      PopupMenuButton<_ContactMenuAction>(
                        key: Key('contact-menu-${contact.id}'),
                        tooltip: '联系人操作',
                        enabled: enabled,
                        padding: EdgeInsets.zero,
                        iconSize: 21,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(32, 28),
                          maximumSize: const Size(32, 28),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        onSelected: (action) {
                          if (action == _ContactMenuAction.edit) {
                            onEdit();
                          } else {
                            onDelete?.call();
                          }
                        },
                        itemBuilder: (context) =>
                            <PopupMenuEntry<_ContactMenuAction>>[
                              const PopupMenuItem<_ContactMenuAction>(
                                value: _ContactMenuAction.edit,
                                child: Row(
                                  children: <Widget>[
                                    Icon(Icons.edit_outlined, size: 18),
                                    SizedBox(width: AppSpacing.sm),
                                    Text('修改备注'),
                                  ],
                                ),
                              ),
                              if (onDelete !=
                                  null) ...<PopupMenuEntry<_ContactMenuAction>>[
                                const PopupMenuDivider(),
                                const PopupMenuItem<_ContactMenuAction>(
                                  value: _ContactMenuAction.delete,
                                  child: Row(
                                    children: <Widget>[
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: AppColors.danger,
                                      ),
                                      SizedBox(width: AppSpacing.sm),
                                      Text(
                                        '删除联系人',
                                        style: TextStyle(
                                          color: AppColors.danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                        icon: const Icon(Icons.more_horiz_rounded),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  key: Key('contact-id-row-${contact.id}'),
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'ID: ${contact.deviceId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.subtle,
                          fontFamily: 'monospace',
                          fontSize: 12,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                    if (!isVoip) ...<Widget>[
                      const SizedBox(width: AppSpacing.xs),
                      AppStatusBadge(
                        key: Key('contact-online-status-${contact.id}'),
                        label: contact.online == true ? '在线' : '离线',
                        tone: contact.online == true
                            ? AppStatusTone.success
                            : AppStatusTone.neutral,
                        showDot: true,
                        plain: true,
                        fontSize: 12,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactAvatar extends StatelessWidget {
  const _ContactAvatar({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final isVoip = contact.isVoip;
    final active = !contact.isDevice || contact.online == true;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: isVoip
            ? AppColors.infoSoft
            : (active ? AppColors.primarySoft : AppColors.surfaceStrong),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Icon(
          isVoip ? Icons.phone_in_talk_outlined : Icons.devices_outlined,
          size: 20,
          color: isVoip
              ? AppColors.info
              : (active ? AppColors.primary : AppColors.disabled),
        ),
      ),
    );
  }
}

class _ContactBadge extends StatelessWidget {
  const _ContactBadge({
    required this.label,
    required this.color,
    required this.background,
    required this.border,
  });

  final String label;
  final Color color;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppInlineNotice(
      message: message,
      tone: AppStatusTone.danger,
      action: TextButton(onPressed: onRetry, child: const Text('重试')),
    );
  }
}

class _SectionLoading extends StatelessWidget {
  const _SectionLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _SectionEmpty extends StatelessWidget {
  const _SectionEmpty({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 20, color: AppColors.subtle),
          const SizedBox(width: AppSpacing.xs),
          Text(message, style: const TextStyle(color: AppColors.subtle)),
        ],
      ),
    );
  }
}

class _RemarkDialog extends StatefulWidget {
  const _RemarkDialog({required this.initialValue});

  final String initialValue;

  @override
  State<_RemarkDialog> createState() => _RemarkDialogState();
}

class _RemarkDialogState extends State<_RemarkDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  int get _count => _controller.text.runes.length;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue)
      ..addListener(_onChanged);
  }

  void _onChanged() {
    setState(() => _errorText = null);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _save() {
    final value = _controller.text.trim();
    if (value.runes.length > 64) {
      setState(() => _errorText = '备注最多 64 个字符');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('修改备注'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              key: const Key('contact-remark-field'),
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                hintText: '备注名称，留空可清除',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '$_count / 64',
                style: TextStyle(
                  color: _count > 64 ? AppColors.danger : AppColors.subtle,
                  fontSize: 11,
                ),
              ),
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
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ),
        SizedBox(
          width: 112,
          height: 44,
          child: FilledButton(onPressed: _save, child: const Text('保存')),
        ),
      ],
    );
  }
}
