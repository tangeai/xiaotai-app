import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/devices/device_services.dart';

class PluginEditor extends ConsumerStatefulWidget {
  const PluginEditor({super.key, this.detail});
  final DevicePluginDetail? detail;
  @override
  ConsumerState<PluginEditor> createState() => _PluginEditorState();
}

class _PluginEditorState extends ConsumerState<PluginEditor> {
  late String name = widget.detail?.name ?? '',
      description = widget.detail?.description ?? '',
      action = widget.detail?.action ?? '';
  late final inputs = [
    for (final p in widget.detail?.inputParams ?? <DevicePluginParameter>[])
      Json.of(p.rawFields),
  ];
  late final outputs = [
    for (final p in widget.detail?.returnParams ?? <DevicePluginParameter>[])
      Json.of(p.rawFields),
  ];
  bool busy = false;
  bool confirming = false;
  late final String baseline;
  String get snapshot =>
      jsonEncode([name, description, action, inputs, outputs]);
  @override
  void initState() {
    super.initState();
    baseline = snapshot;
  }

  Future<void> confirmDiscard() async {
    if (busy || confirming || snapshot == baseline) return;
    confirming = true;
    try {
      final discard = await showAppConfirmDialog(
        context,
        title: '修改尚未保存',
        message: '确定放弃本次设备插件修改吗？',
        confirmLabel: '放弃修改',
        destructive: true,
      );
      if (discard && mounted && !busy) Navigator.pop(context);
    } finally {
      confirming = false;
    }
  }

  String? error;
  Future<void> save({bool remove = false}) async {
    if (busy) return;
    final id = widget.detail?.id;
    if (remove) {
      if (id == null ||
          !await showAppConfirmDialog(
            context,
            title: '删除设备插件',
            message: '确定删除“${widget.detail!.name}”？删除前请确认其他角色的引用。',
            confirmLabel: '删除',
            destructive: true,
          ) ||
          !mounted) {
        return;
      }
    } else {
      if (name.trim().isEmpty ||
          !RegExp(r'^[A-Za-z0-9_]{1,64}$').hasMatch(action)) {
        setState(() => error = '请填写名称，功能标识须为 1 至 64 位字母、数字或下划线');
        return;
      }
      for (final rows in [inputs, outputs]) {
        final seen = <String>{};
        for (final p in rows) {
          final key = p['name'] as String? ?? '';
          if (!RegExp(r'^[A-Za-z0-9_]+$').hasMatch(key) || !seen.add(key)) {
            setState(() => error = '参数名称应由字母、数字或下划线组成且不能重复');
            return;
          }
        }
      }
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final body = {
        'name': name.trim(),
        'description': description,
        'action': action,
        'input_params': inputs,
        'return_params': outputs,
      };
      const path = '/v1/ai/plugins';
      if (id == null) {
        await api.post<void>(
          path,
          serviceKind: ServiceKind.ai,
          data: body,
          decode: (_) {},
        );
      } else if (remove) {
        await api.delete<void>(
          '$path/${segment(id)}',
          serviceKind: ServiceKind.ai,
          decode: (_) {},
        );
      } else {
        await api.put<void>(
          '$path/${segment(id)}',
          serviceKind: ServiceKind.ai,
          data: body,
          decode: (_) {},
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = operationFailure(e);
        });
      }
    }
  }

  Widget field(
    String label,
    String initial,
    ValueChanged<String> changed, {
    bool multiline = false,
  }) => TextFormField(
    initialValue: initial,
    enabled: !busy,
    onChanged: (value) => setState(() => changed(value)),
    maxLines: multiline ? 3 : 1,
    decoration: InputDecoration(labelText: label),
  );
  Widget parameters(String title, List<Json> list) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        trailing: TextButton(
          onPressed: busy
              ? null
              : () => setState(() => list.add({'name': '', 'type': 'string'})),
          child: const Text('添加参数'),
        ),
      ),
      for (final p in list)
        Card(
          key: ObjectKey(p),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                field('参数名称', '${p['name'] ?? ''}', (s) => p['name'] = s),
                DropdownButton<String>(
                  isExpanded: true,
                  value: '${p['type'] ?? 'string'}',
                  items: [
                    for (final type in {
                      'string',
                      'integer',
                      'boolean',
                      'array',
                      'object',
                      if (p['type'] != null) '${p['type']}',
                    })
                      DropdownMenuItem(value: type, child: Text(type)),
                  ],
                  onChanged: busy ? null : (s) => setState(() => p['type'] = s),
                ),
                field(
                  '参数说明',
                  '${p['description'] ?? ''}',
                  (s) => p['description'] = s,
                ),
                field(
                  '默认值',
                  '${p['default_value'] ?? ''}',
                  (s) => p['default_value'] = s,
                ),
                field(
                  '枚举值（每行一项）',
                  (p['enum'] as List?)?.join('\n') ?? '',
                  (s) => p['enum'] = s.isEmpty ? [] : s.split('\n'),
                  multiline: true,
                ),
                SwitchListTile(
                  title: const Text('必填'),
                  value: p['required'] == true,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => p['required'] = v),
                ),
                TextButton(
                  onPressed: busy ? null : () => setState(() => list.remove(p)),
                  child: const Text('移除参数'),
                ),
              ],
            ),
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !busy && snapshot == baseline,
    onPopInvokedWithResult: (popped, _) async {
      if (!popped) await confirmDiscard();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.detail == null ? '新建设备插件' : '编辑设备插件')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field('名称', name, (v) => name = v),
            field('描述', description, (v) => description = v),
            field('功能标识（Action）', action, (v) => action = v),
            parameters('输入参数', inputs),
            parameters('返回参数', outputs),
            if (error != null) Text(error!),
            if (busy) const LinearProgressIndicator(),
            FilledButton(
              onPressed: busy ? null : save,
              child: const Text('保存设备插件'),
            ),
            if (widget.detail != null)
              TextButton(
                onPressed: busy ? null : () => save(remove: true),
                child: const Text('删除设备插件'),
              ),
          ],
        ),
      ),
    ),
  );
}
