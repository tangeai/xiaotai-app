import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_services.dart';

class ReminderSettings extends ConsumerStatefulWidget {
  const ReminderSettings({required this.device, super.key});
  final String device;
  @override
  ConsumerState<ReminderSettings> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<ReminderSettings> {
  final interval = TextEditingController();
  bool busy = false, loaded = false;
  String? message;
  @override
  void initState() {
    super.initState();
    unawaited(update());
  }

  @override
  void dispose() {
    interval.dispose();
    super.dispose();
  }

  Future<void> update({bool save = false}) async {
    if (busy || (save && !loaded)) return;
    final seconds = int.tryParse(interval.text);
    if (save && (seconds == null || seconds < 60 || seconds > 86400)) {
      setState(() => message = '请输入 60 至 86400 秒');
      return;
    }
    final service = ref.read(deviceServicesProvider);
    final path = '/v1/push/user/preferences/${segment(widget.device)}/alarm';
    setState(() => busy = true);
    try {
      final result = save
          ? (await service.api.put(
              path,
              serviceKind: ServiceKind.user,
              data: {'interval_seconds': seconds},
              decode: object,
            )).data
          : await service.read(path);
      if (!mounted) return;
      loaded = true;
      interval.text = '${result['interval_seconds'] ?? 60}';
      message = save ? '已保存' : null;
    } catch (e) {
      if (!save) loaded = false;
      message = operationFailure(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('异常提醒'),
    children: [
      const Text('请在微信小程序中授权接收异常提醒。开启 AI 识别后生效。'),
      if (loaded) ...[
        const Text('提醒间隔仅对本人在此设备上的同类提醒生效。'),
        TextField(
          controller: interval,
          enabled: !busy,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '提醒间隔（秒）'),
        ),
        Wrap(
          children: [
            for (final minutes in [1, 5, 10])
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        interval.text = '${minutes * 60}';
                        message = null;
                      }),
                child: Text('$minutes 分钟'),
              ),
          ],
        ),
      ],
      if (message != null) Text(message!),
      Wrap(
        children: [
          TextButton(
            onPressed: busy ? null : update,
            child: const Text('重新加载'),
          ),
          if (loaded)
            TextButton(
              onPressed: busy ? null : () => update(save: true),
              child: const Text('保存间隔'),
            ),
        ],
      ),
    ],
  );
}

final _reminder = FutureProvider.autoDispose.family<Json, String>(
  (ref, id) => ref
      .watch(deviceServicesProvider)
      .read('/v1/push/user/references/${segment(id)}'),
);

class AlertPage extends ConsumerWidget {
  const AlertPage({required this.reference, super.key});
  final String reference;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('异常提醒')),
    body: ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (reference.isEmpty)
          const Text('请从有效的提醒打开详情')
        else
          ref
              .watch(_reminder(reference))
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => ListTile(
                  title: Text(operationFailure(e)),
                  trailing: TextButton(
                    onPressed: () => ref.invalidate(_reminder(reference)),
                    child: const Text('重试'),
                  ),
                ),
                data: (data) => ListTile(
                  title: Text('${data['label_text'] ?? '未提供标签'}'),
                  subtitle: Text('设备 ID · ${data['device_id']}'),
                  onTap: () => openDevicePage<void>(
                    context,
                    RecognitionPage(data['device_id'] as String),
                  ),
                  trailing: const Text('调整提醒设置'),
                ),
              ),
        FilledButton(
          onPressed: () => context.go('/devices'),
          child: const Text('查看设备列表'),
        ),
      ],
    ),
  );
}
