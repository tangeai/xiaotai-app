import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr/qr.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_id_scanner_page.dart';
import 'package:thingconnect/features/devices/device_services.dart';

Future<void> scanShare(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function(String) bind,
) async {
  final origin = ref.read(appConfigProvider).apiBaseUri.origin;
  final raw = await DeviceIdScannerPage.open(
    context,
    shareParser: (text) =>
        invitationToken(text, origin) != null || scannedId(text) != null
        ? text
        : null,
  );
  if (raw == null || !context.mounted) return;
  final token = invitationToken(raw, origin);
  if (token == null) {
    await bind(scannedId(raw)!);
    return;
  }
  final yes = await showAppConfirmDialog(
    context,
    title: '接收设备分享',
    message: '确认将这台设备加入你的设备列表？',
    confirmLabel: '接收分享',
  );
  if (!yes || !context.mounted) return;
  try {
    await ref.read(deviceServicesProvider).claim(token);
    if (context.mounted) {
      await ref.read(deviceListControllerProvider.notifier).load();
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(operationFailure(e))));
    }
  }
}

class SharePage extends ConsumerStatefulWidget {
  const SharePage({required this.deviceId, required this.manage, super.key});
  final String deviceId;
  final bool manage;
  @override
  ConsumerState<SharePage> createState() => _ShareState();
}

class _ShareState extends ConsumerState<SharePage> {
  List<Json> entries = [];
  QrImage? image;
  Timer? expiry;
  DateTime? expiresAt;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void dispose() {
    expiry?.cancel();
    super.dispose();
  }

  Future<void> load({Json? revoke}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      image = null;
    });
    final api = ref.read(deviceServicesProvider);
    try {
      if (widget.manage) {
        if (revoke != null) {
          await api.removeShare(
            revoke['id'] as String,
            received: false,
            claimed: claimed(revoke),
          );
          if (!mounted) return;
        }
        entries = await api.list(
          '$sharesPath/manage',
          query: {'device_id': widget.deviceId},
        );
      } else {
        final data = await api.invite(widget.deviceId);
        if (!mounted) return;
        final link =
            '${ref.read(appConfigProvider).apiBaseUri.origin}/device-share#${data['token']}';
        image = QrImage(
          QrCode.fromData(data: link, errorCorrectLevel: QrErrorCorrectLevel.M),
        );
        final until = DateTime.fromMillisecondsSinceEpoch(
          (data['expires_at'] as int) * 1000,
        );
        expiresAt = until;
        expiry = Timer(until.difference(DateTime.now()), () {
          if (mounted) {
            setState(() {
              image = null;
              error = '二维码已过期';
            });
          }
        });
      }
    } catch (e) {
      error = operationFailure(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool claimed(Json row) =>
      row['claimed'] as bool? ?? (row['recipient_email'] ?? '') != '';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.manage ? '管理分享' : '分享设备')),
    body: ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (busy)
          const LinearProgressIndicator()
        else if (error != null) ...[
          Text(error!),
          TextButton(
            onPressed: load,
            child: Text(widget.manage ? '重新加载' : '重新生成'),
          ),
        ] else if (widget.manage) ...[
          if (entries.isEmpty) const Center(child: Text('暂无邀请或分享')),
          for (final taken in [true, false])
            if (entries.any((r) => claimed(r) == taken)) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  taken ? '已分享给' : '待领取的邀请',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final row in entries.where((r) => claimed(r) == taken))
                ListTile(
                  tileColor: Colors.white,
                  title: Text(claimed(row) ? '已分享' : '待领取'),
                  subtitle: Text(
                    claimed(row)
                        ? (row['recipient_email'] as String? ?? '已领取')
                        : '截止 ${DateTime.fromMillisecondsSinceEpoch((row['expires_at'] as int) * 1000)}',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final action = claimed(row) ? '撤销访问' : '取消邀请';
                      final yes = await showAppConfirmDialog(
                        context,
                        title: action,
                        message: claimed(row)
                            ? '撤销后，该访客将无法继续使用这台设备。'
                            : '取消后，这张二维码将失效。',
                        confirmLabel: action,
                      );
                      if (mounted && yes) await load(revoke: row);
                    },
                    child: Text(claimed(row) ? '撤销访问' : '取消邀请'),
                  ),
                ),
            ],
        ] else if (image != null) ...[
          Center(child: Text('有效至 ${expiresAt.toString().split(".").first}')),
          const SizedBox(height: 8),
          const Text(
            '请对方使用小钛「扫一扫」接收设备。仅向可信任的人展示此码。',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Center(
            child: CustomPaint(
              size: const Size.square(248),
              painter: _CodePainter(image!),
            ),
          ),
        ],
      ],
    ),
  );
}

class _CodePainter extends CustomPainter {
  const _CodePainter(this.image);
  final QrImage image;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final cell = (size.shortestSide / (image.moduleCount + 8)).floorToDouble();
    final offset = (size.shortestSide - image.moduleCount * cell) / 2;
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var y = 0; y < image.moduleCount; y++) {
      for (var x = 0; x < image.moduleCount; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(offset + x * cell, offset + y * cell, cell, cell),
            ink,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_CodePainter oldDelegate) => image != oldDelegate.image;
}
