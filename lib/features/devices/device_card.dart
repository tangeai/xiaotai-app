import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_sharing.dart';
import 'package:thingconnect/features/group_talk/group_talk_models.dart';

enum _DeviceMenuAction {
  group,
  history,
  rename,
  information,
  invite,
  manage,
  reset,
}

class DeviceCard extends StatelessWidget {
  const DeviceCard({
    this.recognition,
    this.onRecognition,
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

  final VoidCallback? onRecognition;
  final bool? recognition;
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
    final blocked = !effectiveOnline
        ? '设备离线，请下拉刷新后重试'
        : device.shared
        ? device.info['watch_lease_v1'] == true
              ? null
              : '该设备暂不支持共享实时查看'
        : (device.info['profiles'] as Map?)?['stream'] == null
        ? '设备尚未上报实时播放能力，请刷新后重试'
        : null;
    final name = agentRoleSummary.roleName;
    final scale = (MediaQuery.sizeOf(context).width / 375).clamp(0.85, 1.15);
    return Stack(
      children: [
        AppSurface(
          padding: EdgeInsets.fromLTRB(
            14 * scale,
            (device.shared ? 20 : 14) * scale,
            14 * scale,
            14 * scale,
          ),
          radius: 12 * scale,
          shadow: null,
          borderColor: effectiveOnline
              ? const Color(0xffa8d4be)
              : AppColors.line,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _DeviceVisual(online: effectiveOnline, scale: scale),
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
                            if (name != null && name.isNotEmpty)
                              Flexible(
                                child: Container(
                                  margin: const EdgeInsets.only(left: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xffedf4ef),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '角色：$name',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xff46634e),
                                      fontWeight: FontWeight.w500,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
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
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size.square(44),
                        backgroundColor: const Color(0xfff2f2f2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      onPressed: () => _showActionSheet(context),
                      icon: const Icon(
                        Icons.more_horiz,
                        size: 18,
                        color: AppColors.ink,
                      ),
                    ),
                ],
              ),
              SizedBox(height: 11 * scale),
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: isBusy ? null : onGroupTalk,
                      style: TextButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(0, 44),
                        backgroundColor: const Color(0xffebf5ef),
                        foregroundColor: const Color(0xff216342),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      icon: const Icon(Icons.groups_outlined, size: 17),
                      label: Text(
                        '多人对讲',
                        style: TextStyle(fontSize: 13 * scale),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('device-live-action'),
                      style: OutlinedButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        backgroundColor: blocked == null
                            ? const Color(0xfff2f2f2)
                            : AppColors.surfaceMuted,
                        foregroundColor: blocked == null
                            ? AppColors.ink
                            : AppColors.muted,
                        textStyle: TextStyle(
                          fontSize: 13 * scale,
                          fontWeight: FontWeight.w500,
                        ),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      onPressed: isBusy
                          ? null
                          : blocked == null
                          ? onLive
                          : () => ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(blocked))),
                      icon: SvgPicture.string(
                        '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9.2" fill="none" stroke="black" stroke-width="1.8"/><path d="M10.2 8.6 15.8 12l-5.6 3.4Z" fill="black"/></svg>''',
                        key: const Key('device-live-icon'),
                        width: 15 * scale,
                        height: 15 * scale,
                        colorFilter: ColorFilter.mode(
                          blocked == null ? AppColors.ink : AppColors.muted,
                          BlendMode.srcIn,
                        ),
                      ),
                      label: const Text('实时查看'),
                    ),
                  ),
                ],
              ),
              if (!device.shared) SizedBox(height: 7 * scale),
              const Divider(height: 1, thickness: .5, color: Color(0xffe6ebe8)),
              SizedBox(height: 3 * scale),
              Row(
                key: const Key('device-actions-section'),
                children: [
                  _Link(
                    key: const Key('device-agent-summary'),
                    label: 'AI 角色',
                    active:
                        agentRoleSummary.status == AgentRoleSummaryStatus.loaded
                        ? name?.isNotEmpty
                        : null,
                    onTap: onAgents,
                  ),
                  _Link(
                    key: const Key('device-recognition-action'),
                    label: 'AI 识别',
                    active: recognition,
                    onTap:
                        onRecognition ??
                        () => openDevicePage<void>(
                          context,
                          RecognitionPage(
                            device.deviceId,
                            shared: device.shared,
                          ),
                        ),
                  ),
                  _Link(
                    key: const Key('device-contacts-action'),
                    label: '联系人',
                    active: true,
                    onTap: onContacts,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (device.shared)
          Positioned(
            left: 0,
            top: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xff087a41),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomRight: Radius.circular(7),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: const Text(
                '分享',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  height: 1.6,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _handleMenuAction(BuildContext context, _DeviceMenuAction action) {
    switch (action) {
      case _DeviceMenuAction.group:
        onGroupTalk();
      case _DeviceMenuAction.history:
        openDevicePage<void>(
          context,
          ActivityPage.conversations(device.deviceId),
        );
      case _DeviceMenuAction.invite:
      case _DeviceMenuAction.manage:
        if (!device.shared) {
          showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            isScrollControlled: true,
            builder: (_) => FractionallySizedBox(
              heightFactor: .84,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: SharePage(
                  name: device.displayName,
                  deviceId: device.deviceId,
                  manage: action == _DeviceMenuAction.manage,
                ),
              ),
            ),
          );
        }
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
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .9,
      ),
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '更多操作',
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          device.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xff89938d),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _sheetItem(context, _DeviceMenuAction.group, '多人对讲'),
                    _sheetItem(context, _DeviceMenuAction.history, 'AI 对话记录'),
                    _sheetItem(
                      context,
                      _DeviceMenuAction.rename,
                      device.deviceName.isEmpty ? '设置设备名称' : '修改设备名称',
                    ),
                    _sheetItem(context, _DeviceMenuAction.information, '设备信息'),
                    if (!device.shared) ...[
                      const Divider(height: 1),
                      _sheetItem(context, _DeviceMenuAction.invite, '分享设备'),
                      _sheetItem(context, _DeviceMenuAction.manage, '管理分享'),
                    ],
                    const Divider(
                      height: 6,
                      thickness: 6,
                      color: Color(0xfff5f6f5),
                    ),
                    _sheetItem(
                      context,
                      _DeviceMenuAction.reset,
                      device.shared ? '退出分享' : '解绑设备',
                      destructive: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minLeadingWidth: 20,
      horizontalTitleGap: 11,
      minVerticalPadding: 11,
      minTileHeight: 64,
      key: action == _DeviceMenuAction.group
          ? const Key('device-group-talk-summary')
          : null,
      leading: SvgPicture.string(
        _menuIcon(action, device.shared),
        width: 20,
        height: 20,
        colorFilter: ColorFilter.mode(
          color ?? const Color(0xff6e7b73),
          BlendMode.srcIn,
        ),
      ),
      title: Text(
        label,
        style: TextStyle(
          color: color ?? const Color(0xff242b27),
          fontSize: 14,
          height: 1.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: Text(
        switch (action) {
          _DeviceMenuAction.group => groupTalkSummary.label,
          _DeviceMenuAction.history => '查看设备与 AI 的历史文字对话',
          _DeviceMenuAction.invite => '用二维码邀请他人使用这台设备',
          _DeviceMenuAction.manage => '查看邀请和已分享的账号，可撤回分享',
          _DeviceMenuAction.rename => '为设备设置方便辨认的名称',
          _DeviceMenuAction.information => '查看设备 ID 及播放、通话能力',
          _DeviceMenuAction.reset =>
            device.shared ? '退出后，此设备将从你的列表移除' : '移除设备并清除绑定关系',
        },
        style: const TextStyle(
          fontSize: 12,
          height: 1.5,
          color: Color(0xff89938d),
        ),
      ),
      trailing: destructive
          ? null
          : const Icon(Icons.chevron_right, size: 16, color: Color(0xffa1aaa5)),
      onTap: () => Navigator.pop(context, action),
    );
  }

  Future<void> _showDeviceInformation(BuildContext context) {
    final hardware = device.info['hardware'] as Map?;
    final profiles = device.info['profiles'] as Map?;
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
              if (!device.shared)
                _DeviceInfoRow(label: '绑定时间', value: bindTime),
              for (final item in [
                ('状态', device.online ? '在线' : '离线'),
                ('芯片型号', hardware?['chip_model']),
                ('开发板型号', hardware?['board_model']),
                ('固件来源', device.info['firmware_family']),
                ('固件版本', device.info['firmware_version']),
                ('固件构建号', device.info['build_number']),
              ])
                _DeviceInfoRow(
                  label: item.$1,
                  value: item.$2?.toString() ?? '未上报',
                  showDivider: false,
                ),
              const Text('设备能力', style: TextStyle(fontWeight: FontWeight.w600)),
              for (final scene in [
                ('stream', '实时查看'),
                ('voip', '微信通话'),
                ('call', '设备间通话'),
              ])
                ExpansionTile(
                  title: Text(scene.$2),
                  children: [
                    if (profiles?[scene.$1] case final Map profile)
                      for (final item in [
                        ('设备发送声音', 'up_audio_mt'),
                        ('设备接收声音', 'down_audio_mt'),
                        ('设备发送画面', 'up_video_mt'),
                        ('设备接收画面', 'down_video_mt'),
                      ])
                        _DeviceInfoRow(
                          label: item.$1,
                          value: mediaSupport(profile, item.$2),
                        )
                    else
                      const Text('未上报'),
                  ],
                ),
              ExpansionTile(
                title: const Text('原始信息'),
                children: [
                  SelectableText(
                    const JsonEncoder.withIndent('  ').convert({
                      'device_id': device.deviceId,
                      'device_name': device.deviceName,
                      'online': device.online,
                      ...device.info,
                    }),
                  ),
                ],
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

String mediaSupport(Map profile, String key) {
  final value = switch (key) {
    'up_video_mt' => profile['has_camera'] ?? profile[key],
    'down_video_mt' => profile['has_screen'] ?? profile[key],
    _ => profile[key],
  };
  if (value == null) return '未上报';
  final enabled = value is bool
      ? value
      : (value is List ? value : [value]).any(
          (x) =>
              x is String &&
              x.trim().isNotEmpty &&
              x.trim().toLowerCase() != 'none',
        );
  return enabled ? '支持' : '不支持';
}

class _Link extends StatelessWidget {
  const _Link({
    required this.label,
    required this.active,
    required this.onTap,
    super.key,
  });
  final String label;
  final bool? active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
    child: TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(0, 44),
        foregroundColor: const Color(0xff2c594a),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            active == true ? Icons.circle : Icons.circle_outlined,
            size: 7,
            color: active == null
                ? const Color(0xffa1aaa5)
                : active!
                ? const Color(0xff078544)
                : const Color(0xff909992),
          ),
          const SizedBox(width: 4),
          Flexible(child: Text(label, style: const TextStyle(fontSize: 13.5))),
          const Icon(Icons.chevron_right, size: 12, color: Color(0xff758c80)),
        ],
      ),
    ),
  );
}

const deviceRobotSvg =
    '''<svg viewBox="0 0 48 48" xmlns="http://www.w3.org/2000/svg"><g fill="none" stroke="currentColor" stroke-width="2"><rect x="9" y="14" width="30" height="25" rx="7"/><path d="M24 6v8 M20 30q4 5 8 0"/></g><g fill="currentColor"><circle cx="24" cy="7" r="2"/><circle cx="18" cy="24" r="2"/><circle cx="30" cy="24" r="2"/><rect x="4" y="23" width="4" height="9" rx="2"/><rect x="40" y="23" width="4" height="9" rx="2"/></g></svg>''';

class _DeviceVisual extends StatelessWidget {
  const _DeviceVisual({required this.online, required this.scale});
  final double scale;

  final bool online;

  @override
  Widget build(BuildContext context) {
    final active = online;
    return Container(
      key: const Key('device-visual'),
      width: 44 * scale,
      constraints: BoxConstraints(minHeight: 44 * scale),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? const Color(0xffe9f8ef) : const Color(0xfff1f3f2),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.string(
            deviceRobotSvg,
            width: 24 * scale,
            height: 24 * scale,
            colorFilter: ColorFilter.mode(
              active ? const Color(0xff078544) : const Color(0xff737d77),
              BlendMode.srcIn,
            ),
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

// Geometry follows the 40 rpx WeChat menu canvas and 2 rpx strokes.
String _menuIcon(_DeviceMenuAction action, bool shared) {
  final shape = switch (action) {
    _DeviceMenuAction.group =>
      '<ellipse cx="20" cy="11" rx="6" ry="8"/><path d="M7 34v-2a13 11 0 0 1 26 0v2Z"/>',
    _DeviceMenuAction.history =>
      '<rect x="6" y="6" width="28" height="28" rx="5"/><path d="M12 15h16M12 23h16"/>',
    _DeviceMenuAction.rename =>
      '<rect x="15" y="4" width="10" height="32" rx="1" transform="rotate(40 20 20)"/>',
    _DeviceMenuAction.information =>
      '<circle cx="20" cy="20" r="14"/><path d="M20 18v9M20 12v1"/>',
    _DeviceMenuAction.invite =>
      '<path d="M6 31V22Q6 13 16 13H33M25 5L33 13L25 21"/>',
    _DeviceMenuAction.manage =>
      '<circle cx="13" cy="12" r="6"/><circle cx="28" cy="13" r="5"/><path d="M4 32v-3a9 9 0 0 1 18 0v3ZM24 21q11-1 11 11h-9"/>',
    _DeviceMenuAction.reset =>
      shared
          ? '<path d="M22 6H6V34H22M15 20H35M27 12L35 20L27 28"/>'
          : '<path d="M6 6H34M11 11H29V34H11Z"/>',
  };
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40"><g stroke="black" stroke-width="2" fill="none" stroke-linejoin="round" stroke-linecap="round">$shape</g></svg>';
}
