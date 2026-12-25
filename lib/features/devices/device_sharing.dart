import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr/qr.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/core/network/api_failure.dart';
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
  final claimed = await Navigator.push<bool>(
    context,
    MaterialPageRoute(builder: (_) => ClaimPage(token: token)),
  );
  if (context.mounted && claimed == true) {
    await ref.read(deviceListControllerProvider.notifier).load();
  }
}

class ClaimPage extends ConsumerStatefulWidget {
  const ClaimPage({required this.token, super.key});
  final String token;
  @override
  ConsumerState<ClaimPage> createState() => _ClaimState();
}

class _ClaimState extends ConsumerState<ClaimPage> {
  String? message;
  bool retry = false;
  @override
  void initState() {
    super.initState();
    unawaited(claim());
  }

  Future<void> claim() async {
    setState(() {
      message = null;
      retry = false;
    });
    try {
      await ref.read(deviceServicesProvider).claim(widget.token);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final code = e is AppFailure ? e.businessCode : null;
      setState(() {
        retry = !const [40300, 40401, 409, 401].contains(code);
        message = switch (code) {
          40401 => '二维码已过期、被领取或取消，请向设备主人索取新码。',
          40300 => '不能领取自己分享的设备。',
          409 => '你已收到这台设备的分享，可在设备列表查看。',
          _ => operationFailure(e),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('领取分享')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (message == null) ...[
          const LinearProgressIndicator(),
          const Text('正在领取分享…'),
        ] else ...[
          Text(message!),
          if (retry) FilledButton(onPressed: claim, child: const Text('重试')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('返回设备列表'),
          ),
        ],
      ],
    ),
  );
}

class SharePage extends ConsumerStatefulWidget {
  const SharePage({
    required this.deviceId,
    required this.manage,
    this.name,
    super.key,
  });
  final String deviceId;
  final bool manage;
  final String? name;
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

  bool saving = false;
  Future<void> saveCode() async {
    final current = image;
    if (saving || current == null) return;
    setState(() => saving = true);
    try {
      final recorder = ui.PictureRecorder();
      _CodePainter(current).paint(Canvas(recorder), const Size.square(768));
      final picture = recorder.endRecording();
      final bitmap = picture.toImageSync(768, 768);
      picture.dispose();
      final bytes = await bitmap
          .toByteData(format: ui.ImageByteFormat.png)
          .whenComplete(bitmap.dispose);
      if (!mounted || image != current || expiresAt!.isBefore(DateTime.now())) {
        return;
      }
      await FilePicker.platform.saveFile(
        fileName: 'device-share.png',
        bytes: bytes!.buffer.asUint8List(),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('保存失败，请检查文件权限后重试')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool claimed(Json row) =>
      row['claimed'] as bool? ?? (row['recipient_email'] ?? '') != '';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      actions: const [CloseButton()],
      title: Text(widget.manage ? '管理分享' : '分享设备'),
    ),
    body: ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (widget.name != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              widget.name!,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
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
          const SizedBox(height: 6),
          const Text(
            '领取后，对方可使用 AI 识别、查看新的会议纪要和识图记录，并订阅异常提醒。',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Center(
            child: CustomPaint(
              size: const Size.square(248),
              painter: _CodePainter(image!),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: saving ? null : saveCode,
            child: const Text('保存二维码'),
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

Future<void> showSharingSheet(
  BuildContext context,
  String name,
  String id, {
  required bool manage,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) => FractionallySizedBox(
    heightFactor: .84,
    child: ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      child: SharePage(name: name, deviceId: id, manage: manage),
    ),
  ),
);
