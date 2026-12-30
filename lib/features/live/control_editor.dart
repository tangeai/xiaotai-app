import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/devices/device_services.dart';

Json controlPatch(Json config, Json base) {
  Json diff(Map a, Map b) => {
    for (final k in a.keys)
      if (k != 'values' && a[k] != b[k]) k as String: a[k],
  };
  final pad = object(config['dpad']), original = object(base['dpad']);
  final defaults = rows(base['keys']);
  final keys = <Json>[];
  for (final key in rows(config['keys'])) {
    final changed = diff(
      key,
      defaults.singleWhere((e) => e['slot'] == key['slot']),
    );
    if (changed.isNotEmpty) keys.add({...changed, 'slot': key['slot']});
  }
  return {
    if (config['default_collapsed'] != base['default_collapsed'])
      'default_collapsed': config['default_collapsed'],
    'dpad': {
      ...diff(pad, original),
      'values': diff(object(pad['values']), object(original['values'])),
    },
    'center': diff(object(config['center']), object(base['center'])),
    'keys': keys,
  };
}

class ControlEditor extends ConsumerStatefulWidget {
  const ControlEditor({
    super.key,
    required this.view,
    required this.device,
    this.deviceName,
    required this.current,
  });
  final Json view;
  final String device;
  final String? deviceName;
  final bool Function() current;
  @override
  ConsumerState<ControlEditor> createState() => _ControlEditorState();
}

class _ControlEditorState extends ConsumerState<ControlEditor> {
  final form = GlobalKey<FormState>();
  final cancel = CancelToken();
  late final config =
      jsonDecode(jsonEncode(widget.view['effective'])) as Map<String, dynamic>;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    cancel.cancel();
    super.dispose();
  }

  Future<void> save(bool reset) async {
    if (busy || widget.view['can_edit'] != true) return;
    if (reset &&
        !await showAppConfirmDialog(
          context,
          title: '恢复默认配置',
          message: '确定恢复设备默认配置吗？',
        )) {
      return;
    }
    if (!mounted || busy) return;
    if (!widget.current()) {
      setState(() => error = '连接已更换，请关闭后重新设置');
      return;
    }
    if (!reset && !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final patch = reset
          ? null
          : controlPatch(
              config,
              object(widget.view['device_default'] ?? widget.view['effective']),
            );
      if (patch != null && utf8.encode(jsonEncode(patch)).length > 4096) {
        error = '配置超过 4096 字节，请精简内容';
        return;
      }
      final response = await ref
          .read(apiClientProvider)
          .put(
            '/v1/user/device/player-controls',
            serviceKind: ServiceKind.user,
            cancelToken: cancel,
            decode: object,
            data: {
              'device_id': widget.device,
              if (reset) 'reset': true else 'controls': patch,
            },
          );
      if (!mounted) return;
      if (!widget.current()) {
        error = '连接已更换，请重新连接确认配置';
        return;
      }
      if (response.data['effective'] is! Map) throw const FormatException();
      Navigator.pop(context, response.data);
    } catch (e) {
      error = operationFailure(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(Map data, String key, String label, int min, int max) =>
      TextFormField(
        initialValue: data[key] as String? ?? '',
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => data[key] = v,
        validator: (v) {
          final value = v ?? '';
          if (key == 'field' &&
              !RegExp(r'^[a-zA-Z0-9_.-]{1,32}$').hasMatch(value)) {
            return '限 1～32 位字母、数字、点、下划线或连字符';
          }
          final n = value.trim().runes.length;
          if (n < min ||
              n > max ||
              RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(value)) {
            return '请输入 $min～$max 字，不含控制字符';
          }
          return null;
        },
      );
  Widget section(Map data, String title, {bool pad = false}) => ExpansionTile(
    maintainState: true,
    title: Text(title),
    children: [
      SwitchListTile(
        title: const Text('显示'),
        value: data['visible'] == true,
        onChanged: (v) => setState(() => data['visible'] = v),
      ),
      if (!pad) field(data, 'label', '名称', 1, data['slot'] == null ? 4 : 6),
      field(data, 'field', '命令字段', 1, 32),
      DropdownButtonFormField<String>(
        initialValue: data['mode'] as String,
        items: [
          const DropdownMenuItem(value: 'click', child: Text('点击')),
          const DropdownMenuItem(value: 'hold', child: Text('按住')),
          if (!pad)
            const DropdownMenuItem(value: 'confirm', child: Text('确认后执行')),
        ],
        onChanged: (v) => setState(() => data['mode'] = v),
      ),
      if (pad)
        for (final item in [
          ('up', '上'),
          ('right', '右'),
          ('down', '下'),
          ('left', '左'),
          ('stop', '停止'),
        ])
          field(data['values'] as Map, item.$1, item.$2, 1, 64)
      else ...[
        field(data, 'value', '命令值', 1, 64),
        field(data, 'stop_value', '停止值', 0, 64),
        field(data, 'confirm_text', '确认文案', 0, 80),
      ],
    ],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '自定义 · ${widget.deviceName ?? widget.device}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: AbsorbPointer(
          absorbing: busy,
          child: Form(
            key: form,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('默认收起'),
                  value: config['default_collapsed'] == true,
                  onChanged: (v) =>
                      setState(() => config['default_collapsed'] = v),
                ),
                section(config['dpad'] as Map, '方向键', pad: true),
                section(config['center'] as Map, '中心键'),
                for (final key in (config['keys'] as List).whereType<Map>())
                  section(key, '${key['slot']}'.toUpperCase()),
                if (error != null) Text(error!),
                if (busy) const LinearProgressIndicator(),
                FilledButton(
                  onPressed: () => save(false),
                  child: const Text('保存配置'),
                ),
                TextButton(
                  onPressed: () => save(true),
                  child: const Text('恢复设备默认'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
