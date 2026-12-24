import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

enum _DeviceMenuAction { rename, information, reset }

class DeviceCard extends StatelessWidget {
  const DeviceCard({
    required this.device,
    required this.isBusy,
    required this.onRename,
    required this.onReset,
    required this.onLive,
    required this.onAgents,
    required this.onContacts,
    required this.agentRoleSummary,
    required this.groupTalkSummary,
    required this.onGroupTalk,
    super.key,
  });

  final DeviceSummary device;
  final bool isBusy;
  final VoidCallback onRename;
  final VoidCallback onReset;
  final VoidCallback onLive;
  final VoidCallback onAgents;
  final VoidCallback onContacts;
  final AgentRoleCardSummary agentRoleSummary;
  final GroupTalkCardSummary groupTalkSummary;
  final VoidCallback onGroupTalk;

  @override
  Widget build(BuildContext context) {
    final roomSnapshot = groupTalkSummary.snapshot;
    final effectiveOnline = roomSnapshot?.online ?? device.online;
    final actionButtonStyle = OutlinedButton.styleFrom(
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      backgroundColor: const Color(0xffebf5ef),
      foregroundColor: const Color(0xff216342),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    return AppSurface(
      padding: const EdgeInsets.all(14),
      shadow: null,
      borderColor: effectiveOnline ? const Color(0xffa8d4be) : AppColors.line,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _DeviceVisual(online: effectiveOnline),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      key: const Key('device-name-row'),
                      children: [
                        Flexible(
                          child: Text(
                            device.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (device.deviceName.isEmpty)
                          IconButton(
                            tooltip: '设置设备名称',
                            onPressed: isBusy ? null : onRename,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'ID: ${device.deviceId}',
                      key: const Key('device-id-row'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xff888888),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (isBusy)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  key: const Key('device-more-action'),
                  tooltip: '更多设备操作',
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(44),
                    backgroundColor: const Color(0xfff2f2f2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  onPressed: () => _showActionSheet(context),
                  icon: const Icon(Icons.more_horiz_rounded),
                ),
            ],
          ),
          Container(
            key: const Key('device-actions-section'),
            padding: const EdgeInsets.only(top: 11),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(AppRadii.card),
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final actions = <Widget>[
                  _DeviceActionButton(
                    actionKey: const Key('device-live-action'),
                    style: effectiveOnline
                        ? actionButtonStyle
                        : actionButtonStyle.copyWith(
                            backgroundColor: const WidgetStatePropertyAll(
                              AppColors.surfaceMuted,
                            ),
                            foregroundColor: const WidgetStatePropertyAll(
                              AppColors.muted,
                            ),
                          ),
                    onPressed: effectiveOnline
                        ? onLive
                        : () => ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('设备离线，请下拉刷新后重试')),
                          ),
                    iconKey: const Key('device-live-icon'),
                    iconSvg: _liveActionIconSvg,
                    label: '实时查看',
                  ),
                  _DeviceActionButton(
                    actionKey: const Key('device-contacts-action'),
                    style: actionButtonStyle,
                    onPressed: onContacts,
                    iconKey: const Key('device-contacts-icon'),
                    iconSvg: _contactsActionIconSvg,
                    label: '联系人',
                  ),
                ];
                return _DeviceActionRow(actions: actions);
              },
            ),
          ),
          const Divider(height: 16),
          Container(
            margin: EdgeInsets.zero,
            color: AppColors.surface,
            child: Material(
              color: Colors.transparent,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: _DeviceSummaryButton(
                      actionKey: const Key('device-agent-summary'),
                      title: 'AI 角色',
                      labelKey: const Key('device-agent-summary-label'),
                      label: agentRoleSummary.label,
                      isFailed:
                          agentRoleSummary.status ==
                          AgentRoleSummaryStatus.failed,
                      onPressed: onAgents,
                    ),
                  ),
                  Container(width: 1, height: 34, color: AppColors.lineStrong),
                  Expanded(
                    child: _DeviceSummaryButton(
                      actionKey: const Key('device-group-talk-summary'),
                      title: '多人对讲',
                      labelKey: const Key('device-group-talk-summary-label'),
                      label: groupTalkSummary.label,
                      isFailed:
                          groupTalkSummary.status ==
                          GroupTalkSummaryStatus.failed,
                      showIndicator: groupTalkSummary.showsRelationshipDot,
                      onPressed: onGroupTalk,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleMenuAction(BuildContext context, _DeviceMenuAction action) {
    switch (action) {
      case _DeviceMenuAction.rename:
        onRename();
      case _DeviceMenuAction.information:
        _showDeviceInformation(context);
      case _DeviceMenuAction.reset:
        onReset();
    }
  }

  Future<void> _showActionSheet(BuildContext context) async {
    final action = await showModalBottomSheet<_DeviceMenuAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                title: const Text('更多操作'),
                subtitle: Text(device.displayName),
                trailing: const CloseButton(),
              ),
              const Divider(),
              _sheetItem(context, _DeviceMenuAction.rename, '修改设备名称'),
              _sheetItem(context, _DeviceMenuAction.information, '设备信息'),
              const Divider(thickness: 6),
              _sheetItem(
                context,
                _DeviceMenuAction.reset,
                '解绑设备',
                destructive: true,
              ),
              const Divider(height: 1),
              ListTile(
                title: const Center(child: Text('取消')),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
    if (context.mounted && action != null) _handleMenuAction(context, action);
  }

  Widget _sheetItem(
    BuildContext context,
    _DeviceMenuAction action,
    String label, {
    bool destructive = false,
  }) {
    final color = destructive ? AppColors.danger : null;
    return ListTile(
      leading: Icon(switch (action) {
        _DeviceMenuAction.rename => Icons.edit_outlined,
        _DeviceMenuAction.information => Icons.info_outline,
        _DeviceMenuAction.reset => Icons.link_off,
      }, color: color),
      title: Text(label, style: TextStyle(color: color, fontSize: 14)),
      subtitle: Text(switch (action) {
        _DeviceMenuAction.rename => '给设备设置易于辨认的名称',
        _DeviceMenuAction.information => '查看设备 ID 及播放、通话能力',
        _DeviceMenuAction.reset => '移除设备并清除绑定关系',
      }, style: const TextStyle(fontSize: 12)),
      trailing: destructive ? null : const Icon(Icons.chevron_right),
      onTap: () => Navigator.pop(context, action),
    );
  }

  Future<void> _showDeviceInformation(BuildContext context) {
    final bindTime = device.bindTime == null
        ? '未知'
        : DateFormat('yyyy-MM-dd HH:mm').format(device.bindTime!);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '设备信息',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              _DeviceInfoRow(
                label: '设备名称',
                value: device.displayName,
                showDivider: false,
              ),
              _DeviceInfoRow(
                label: '设备 ID',
                value: device.deviceId,
                showDivider: false,
              ),
              _DeviceInfoRow(
                label: 'MAC 地址',
                value: device.mac.isEmpty ? '未提供' : device.mac,
                showDivider: false,
              ),
              _DeviceInfoRow(label: '绑定时间', value: bindTime),
              const Text('设备能力', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final item in [
                ('上行视频', device.upVideoMediaType),
                ('下行视频', device.downVideoMediaType),
                ('下行音频', device.downAudioMediaType),
                ('通话类型', device.voipRoomType),
              ])
                _DeviceInfoRow(
                  label: item.$1,
                  value: item.$2.isEmpty ? '未上报' : item.$2,
                  showDivider: false,
                ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 112,
                    height: 44,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('关闭'),
                    ),
                  ),
                  SizedBox(
                    width: 112,
                    height: 44,
                    child: FilledButton(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(
                            text:
                                '设备名称: ${device.displayName}\n设备 ID: ${device.deviceId}\nMAC 地址: ${device.mac.isEmpty ? '未提供' : device.mac}\n绑定时间: $bindTime',
                          ),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('设备信息已复制')),
                        );
                      },
                      child: const Text('复制信息'),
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

class _DeviceSummaryButton extends StatelessWidget {
  const _DeviceSummaryButton({
    required this.actionKey,
    required this.title,
    required this.labelKey,
    required this.label,
    required this.onPressed,
    this.isFailed = false,
    this.showIndicator = false,
  });

  final Key actionKey;
  final String title;
  final Key labelKey;
  final String label;
  final VoidCallback onPressed;
  final bool isFailed;
  final bool showIndicator;

  @override
  Widget build(BuildContext context) {
    final valueColor = isFailed ? AppColors.danger : AppColors.subtle;
    final arrowColor = isFailed ? AppColors.danger : AppColors.subtle;
    return InkWell(
      key: actionKey,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: AppColors.inkSoft,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      if (showIndicator) ...<Widget>[
                        const SizedBox(width: 4),
                        Container(
                          key: const Key('device-group-talk-relationship-dot'),
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    key: labelKey,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: valueColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 17, color: arrowColor),
          ],
        ),
      ),
    );
  }
}

class _DeviceActionButton extends StatelessWidget {
  const _DeviceActionButton({
    required this.actionKey,
    required this.style,
    required this.onPressed,
    required this.iconKey,
    required this.iconSvg,
    required this.label,
  });

  final Key actionKey;
  final ButtonStyle style;
  final VoidCallback onPressed;
  final Key iconKey;
  final String iconSvg;
  final String label;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: actionKey,
      style: style.copyWith(
        minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 44)),
        padding: const WidgetStatePropertyAll<EdgeInsets>(
          EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        ),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          _DeviceActionIcon(key: iconKey, svg: iconSvg),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceActionRow extends StatelessWidget {
  const _DeviceActionRow({required this.actions});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (var index = 0; index < actions.length; index++) ...<Widget>[
          if (index > 0) const SizedBox(width: AppSpacing.xs),
          Expanded(child: actions[index]),
        ],
      ],
    );
  }
}

class _DeviceActionIcon extends StatelessWidget {
  const _DeviceActionIcon({required this.svg, super.key});

  final String svg;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      svg,
      width: 16,
      height: 16,
      colorFilter: ColorFilter.mode(
        IconTheme.of(context).color ?? AppColors.inkSoft,
        BlendMode.srcIn,
      ),
    );
  }
}

const _liveActionIconSvg = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3" y="4" width="18" height="13" rx="2"/>
  <path d="M9 21h6M12 17v4"/>
</svg>
''';

const _contactsActionIconSvg = '''
<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="9" cy="8" r="3"/>
  <path d="M3 20v-2a6 6 0 0 1 12 0v2M16 5a3 3 0 0 1 0 6M21 20v-2a6 6 0 0 0-3-5"/>
</svg>
''';

class _DeviceVisual extends StatelessWidget {
  const _DeviceVisual({required this.online});

  final bool online;

  @override
  Widget build(BuildContext context) {
    final active = online;
    return Container(
      key: const Key('device-visual'),
      width: 44,
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: active ? AppColors.primarySoft : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/wechat/xiaotai-green-small.png',
            width: 26,
            height: 26,
            color: active ? null : AppColors.subtle,
          ),
          Text(
            active ? '在线' : '离线',
            key: const Key('device-online-status'),
            style: TextStyle(
              fontSize: 10,
              color: active ? const Color(0xff078544) : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceInfoRow extends StatelessWidget {
  const _DeviceInfoRow({
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 78,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Expanded(
                child: SelectableText(
                  value,
                  style: const TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: 13,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ),
        if (showDivider) const Divider(),
      ],
    );
  }
}
