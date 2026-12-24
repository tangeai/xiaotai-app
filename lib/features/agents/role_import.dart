import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/auth/session_controller.dart';
import 'package:thingconnect/features/devices/device_services.dart';

// Keep only an uncertainty flag, never the exported file or credentials.
class CopyGuard {
  const CopyGuard(this.user);
  final String user;
  static const storage = FlutterSecureStorage();
  // Keep account identifiers inside encrypted storage, never in key names.
  static const key = 'role_copy_pending_v1';
  Future<Set<String>> _pending() async {
    if (user.isEmpty) throw StateError('未登录');
    return (jsonDecode(await storage.read(key: key) ?? '[]') as List)
        .cast<String>()
        .toSet();
  }

  Future<bool> pending() async => (await _pending()).contains(user);
  Future<void> begin() async {
    final users = await _pending();
    if (!users.add(user)) throw StateError('需核对上次创建结果');
    await storage.write(key: key, value: jsonEncode(users.toList()));
  }

  Future<void> clear() async {
    final users = await _pending()
      ..remove(user);
    if (users.isEmpty) {
      await storage.delete(key: key);
    } else {
      await storage.write(key: key, value: jsonEncode(users.toList()));
    }
  }
}

final copyGuardProvider = Provider(
  (ref) =>
      CopyGuard(ref.watch(sessionControllerProvider).credentials?.userId ?? ''),
);

const roleLimit = 256 * 1024;
const credentialLabels = {
  '/service_config/config/api_key': '服务 API 密钥',
  '/service_config/config/private_key': '服务私钥（PEM）',
  '/service_config/config/asr/provider_params/api_key': 'ASR 服务 API 密钥',
  '/service_config/config/llm/provider_params/api_key': 'LLM 服务 API 密钥',
  '/service_config/config/tts/provider_params/api_key': 'TTS 服务 API 密钥',
};
List<String> roleCredentials(String document) {
  if (utf8.encode(document).length > roleLimit) throw const FormatException();
  final data = jsonDecode(document);
  if (data is! Map ||
      data['version'] != 1 ||
      data['role'] is! Map ||
      data['role']['name'] is! String) {
    throw const FormatException();
  }
  final fields = data['credential_fields'] ?? [];
  if (fields is! List || fields.any((k) => !credentialLabels.containsKey(k))) {
    throw const FormatException();
  }
  return fields.cast<String>().toSet().toList();
}

String copyName(String name, Set<String> taken) {
  final base = name.trim().replaceFirst(RegExp(r'(副本| Copy)\d*$'), '');
  for (int i = 1; ; i++) {
    final suffix = i == 1 ? '副本' : '副本$i';
    final result =
        String.fromCharCodes(base.runes.take(64 - suffix.length)) + suffix;
    if (result != name && !taken.contains(result)) return result;
  }
}

class RoleImport extends ConsumerStatefulWidget {
  const RoleImport({
    super.key,
    required this.taken,
    this.id,
    this.source,
    this.knownIds = const {},
  });
  final Set<String> taken, knownIds;
  final String? id;
  final String? source;
  @override
  ConsumerState<RoleImport> createState() => _ImportState();
}

class _ImportState extends ConsumerState<RoleImport> {
  final cancel = CancelToken();
  final name = TextEditingController(), prompt = TextEditingController();
  final credentials = <String, TextEditingController>{};
  final removed = <Json>[];
  final checked = <Json>{};
  List<Json> issues = [];
  String? document, error;
  Json? preview;
  bool busy = false, completed = false;
  String get path =>
      '/v1/ai/roles${widget.id == null ? '' : '/${segment(widget.id)}'}/import';
  @override
  void initState() {
    super.initState();
    if (widget.source case final String source) {
      document = source;
      for (final key in roleCredentials(source)) {
        credentials[key] = TextEditingController();
      }
    }
  }

  void clearSecrets() {
    for (final field in credentials.values) {
      field.clear();
      field.dispose();
    }
    credentials.clear();
  }

  @override
  void dispose() {
    cancel.cancel();
    clearSecrets();
    name.dispose();
    prompt.dispose();
    super.dispose();
  }

  Future<void> choose() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final content = await ref.read(roleDocumentProvider)();
      if (content == null) return;
      if (!mounted) return;
      final fields = roleCredentials(content);
      clearSecrets();
      for (final field in fields) {
        credentials[field] = TextEditingController();
      }
      document = content;
      preview = null;
      issues = [];
      checked.clear();
      removed.clear();
    } catch (_) {
      error = '请选择 256 KB 以内、版本为 1 的有效角色 JSON 文件';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit({bool save = false, bool remove = false}) async {
    if (busy || document == null || completed) return;
    if (credentials.values.any((c) => c.text.trim().isEmpty)) {
      setState(() => error = '请填写全部服务凭据');
      return;
    }
    if (remove &&
        (!await showAppConfirmDialog(
              context,
              title: '从草稿移除关联',
              message: '仅移除已选的草稿关联。保存前，已有角色和设备配置保持原样。',
              confirmLabel: '移除',
            ) ||
            !mounted)) {
      return;
    }
    if (save) {
      if (preview == null || issues.isNotEmpty) return;
      if (name.text.trim().isEmpty || name.text.trim().runes.length > 64) {
        setState(() => error = '角色名称需为 1～64 个字');
        return;
      }
      if (widget.id != null &&
          !await showAppConfirmDialog(
            context,
            title: '保存角色',
            message: '保存会替换现有角色的配置及关联资源，并影响正在使用它的设备。',
            confirmLabel: '保存',
          )) {
        return;
      }
      if (!mounted || busy) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final guard = save && widget.source != null
        ? ref.read(copyGuardProvider)
        : null;
    try {
      final selection = [
        ...removed,
        if (remove)
          for (final item in checked) {'kind': item['kind'], 'id': item['id']},
      ];
      final payload = {
        'document': document,
        'credentials': {
          for (final e in credentials.entries) e.key: e.value.text,
        },
        if (selection.isNotEmpty) 'remove_resources': selection,
        if (save)
          'edits': [
            {
              'path': ['name'],
              'value': name.text.trim(),
            },
            if (prompt.text !=
                ((preview?['agent_config'] as Map?)?['prompt'] ?? ''))
              {
                'path': ['agent_config', 'prompt'],
                'value': prompt.text,
              },
          ],
      };
      final api = ref.read(apiClientProvider);
      Json decode(Object? value) => value == null && save ? {} : object(value);
      if (save && widget.source != null) {
        await guard!.begin();
        if (!mounted || ref.read(copyGuardProvider) != guard) return;
      }
      final result = save && widget.id != null
          ? (await api.put(
              path,
              serviceKind: ServiceKind.ai,
              data: payload,
              decode: decode,
              cancelToken: cancel,
            )).data
          : (await api.post(
              save ? path : '$path/preview',
              serviceKind: ServiceKind.ai,
              data: payload,
              decode: decode,
              cancelToken: cancel,
              receiveTimeout: const Duration(seconds: 40),
            )).data;
      if (!mounted) return;
      if (save) {
        completed = true;
        final id = widget.id ?? result['id'];
        if (id is! String ||
            id.trim().isEmpty ||
            widget.knownIds.contains(id)) {
          error = '未能确认导入结果，请返回角色列表核对';
          return;
        }
        if (widget.source != null) {
          await guard!.clear();
          if (!mounted) return;
        }
        Navigator.pop(context, id);
        return;
      }
      if (preview == null) {
        name.text = copyName(result['name'] as String, widget.taken);
        prompt.text =
            (result['agent_config'] as Map?)?['prompt'] as String? ?? '';
      }
      issues = rows(result['resource_issues'] ?? []);
      preview = result;
      checked.clear();
      removed
        ..clear()
        ..addAll(selection);
    } catch (e) {
      if (!mounted) return;
      if (save && widget.source != null) {
        if (e is AppFailure &&
            const [40000, 401, 40300, 40400, 40900].contains(e.businessCode)) {
          try {
            await guard!.clear();
          } catch (_) {
            completed = true;
          }
          if (!mounted) return;
        } else {
          completed = true;
        }
      }
      if (save && e is AppFailure && e.businessCode == null) completed = true;
      error = switch (e is AppFailure ? e.businessCode : null) {
        40300 => '无法编辑此角色或访问关联资源',
        400 || 40000 => '请检查文件版本、地域、服务凭据及资源配置',
        _ => save ? '保存结果未确认，请返回列表核对后再试' : '校验失败，请检查文件和网络后重试',
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<String>(
    canPop: !busy && (document == null || completed),
    onPopInvokedWithResult: (popped, _) async {
      if (popped || busy || completed || document == null) return;
      if (await showAppConfirmDialog(
            context,
            title: '修改尚未保存',
            message: '返回会清除本次导入的配置和凭据。',
            confirmLabel: '放弃修改',
          ) &&
          context.mounted) {
        Navigator.pop(context);
      }
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.source == null ? '导入角色配置' : '创建副本')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.id == null
                  ? '导入会填充新角色的草稿，点击「保存」后创建角色。'
                  : '导入会覆盖当前角色配置，点击「保存」后生效。',
            ),
            const Text('仅选择可信文件。导入会校验并关联可用的父角色、MCP 工具、插件和知识库。服务凭据只用于本次导入。'),
            if (!completed && widget.source == null)
              OutlinedButton(
                onPressed: busy ? null : choose,
                child: const Text('选择 JSON 文件'),
              ),
            if (document != null && preview == null) ...[
              for (final entry in credentials.entries)
                TextField(
                  controller: entry.value,
                  enabled: !busy,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: credentialLabels[entry.key],
                  ),
                ),
              FilledButton(
                onPressed: busy ? null : submit,
                child: const Text('导入到草稿'),
              ),
            ],
            if (preview != null) ...[
              TextField(
                controller: name,
                enabled: !busy,
                decoration: const InputDecoration(labelText: '角色名称'),
              ),
              TextField(
                controller: prompt,
                enabled: !busy,
                minLines: 2,
                maxLines: 6,
                decoration: const InputDecoration(labelText: '角色提示词'),
              ),
              if (issues.isNotEmpty) ...[
                const Text('以下资源不可用，可重新校验或勾选要移除的关联。'),
                for (final issue in issues)
                  CheckboxListTile(
                    value: checked.contains(issue),
                    title: Text('${issue['name'] ?? issue['id']}'),
                    subtitle: Text('${issue['kind']}'),
                    onChanged: busy
                        ? null
                        : (v) => setState(() {
                            if (v == true) {
                              checked.add(issue);
                            } else {
                              checked.remove(issue);
                            }
                          }),
                  ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () => submit(remove: checked.isNotEmpty),
                  child: Text(checked.isEmpty ? '重新校验' : '移除所选关联并校验'),
                ),
              ] else
                FilledButton(
                  onPressed: busy || completed
                      ? null
                      : () => submit(save: true),
                  child: const Text('保存'),
                ),
            ],
            if (busy) const LinearProgressIndicator(),
            if (error != null) Text(error!),
          ],
        ),
      ),
    ),
  );
}

final roleDocumentProvider = Provider<Future<String?> Function()>(
  (ref) => () async {
    final file = (await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    ))?.files.single;
    if (file == null) return null;
    if (file.size > roleLimit || file.path == null) {
      throw const FormatException();
    }
    return utf8.decode(
      await File(file.path!)
          .openRead(0, file.size)
          .fold<List<int>>([], (buffer, chunk) => buffer..addAll(chunk)),
    );
  },
);
