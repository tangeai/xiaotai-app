import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/ui/app_confirm_dialog.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/devices/device_services.dart';

final _types = FutureProvider.autoDispose(
  (ref) async => rows(
    (await ref
        .watch(deviceServicesProvider)
        .read('/v1/ai/role-types'))['items'],
  ),
);

class RoleTypes extends ConsumerStatefulWidget {
  const RoleTypes({
    required this.draft,
    required this.voices,
    required this.controller,
    super.key,
  });
  final AgentDraft draft;
  final List<AgentVoice> voices;
  final AgentEditorController controller;
  @override
  ConsumerState<RoleTypes> createState() => _RoleTypesState();
}

class _RoleTypesState extends ConsumerState<RoleTypes> {
  String query = '';
  Future<void> choose(Json item, Json? old, {bool reset = false}) async {
    final d = widget.draft;
    bool keep = false;
    if (reset) {
      if (!await showAppConfirmDialog(
        context,
        title: '恢复默认设定',
        message: '当前角色设定将替换为所选类型的默认设定。',
        confirmLabel: '恢复默认',
      )) {
        return;
      }
    } else if (d.prompt.isNotEmpty &&
        (old == null || d.custom || old['prompt'] != d.prompt)) {
      final result = await showModalBottomSheet<bool>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('保留我的设定'),
                onTap: () => Navigator.pop(context, true),
              ),
              ListTile(
                title: const Text('使用新类型的默认设定'),
                onTap: () => Navigator.pop(context, false),
              ),
              ListTile(
                title: const Text('取消'),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      );
      if (result == null) return;
      keep = result;
    }
    if (!mounted) return;
    final different = !reset && d.voiceModel != item['voice_model'];
    Navigator.pop(
      context,
      d.copyWith(
        typeId: item['id'] as String,
        revision: item['revision'] as int,
        custom: keep,
        prompt: keep ? d.prompt : item['prompt'] as String,
        name: !reset && (d.name.trim().isEmpty || d.name == old?['name'])
            ? item['name'] as String
            : d.name,
        voiceId: reset ? null : item['voice_id'] as String,
        voiceModel: reset ? null : item['voice_model'] as String,
        rate: different
            ? item['voice_model'] == 'seed-tts-2.0'
                  ? 0
                  : 1
            : null,
        pitch: different
            ? item['voice_model'] == 'seed-tts-2.0'
                  ? 0
                  : 1
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('选择角色类型')),
    body: ref
        .watch(_types)
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(_types),
              child: const Text('重新加载类型'),
            ),
          ),
          data: (all) {
            final valid = all.where(
              (m) =>
                  m['name'] is String &&
                  m['id'] is String &&
                  m['revision'] is int &&
                  m['prompt'] is String,
            );
            final old = valid
                .where((m) => m['id'] == widget.draft.typeId)
                .firstOrNull;
            final choices = [
              for (final m in valid)
                for (final v in widget.voices)
                  if (v.id == m['voice_id'] &&
                      v.model == m['voice_model'] &&
                      const [
                        'cosyvoice-v3',
                        'cosyvoice-v3-flash',
                        'seed-tts-2.0',
                      ].contains(v.model) &&
                      '${m['name']} ${v.name}'.toLowerCase().contains(query))
                    (m, v),
            ];
            return ListView(
              padding: const EdgeInsets.all(14),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: '搜索角色类型或声音',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (s) =>
                      setState(() => query = s.toLowerCase().trim()),
                ),
                if (old != null)
                  TextButton(
                    onPressed: () => choose(old, old, reset: true),
                    child: const Text('恢复默认设定'),
                  ),
                if (choices.isEmpty) const Text('暂无匹配的可用角色类型，可直接编辑角色设定。'),
                for (final (item, voice) in choices)
                  ListTile(
                    title: Text(item['name'] as String),
                    subtitle: Text(voice.name),
                    onTap: () => choose(item, old),
                    trailing: voice.hasHttpsSample
                        ? TextButton(
                            onPressed: () async {
                              if (!await widget.controller.previewVoice(
                                    voice,
                                  ) &&
                                  context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('试听失败，请重试')),
                                );
                              }
                            },
                            child: const Text('试听'),
                          )
                        : null,
                  ),
              ],
            );
          },
        ),
  );
}
