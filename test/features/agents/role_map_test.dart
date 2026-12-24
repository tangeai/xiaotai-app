import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/agents/agent_controllers.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/plugin_editor.dart';
import 'package:thingconnect/features/agents/role_import.dart';
import 'package:thingconnect/features/agents/role_types.dart';

import '../../helpers/stub_http_client_adapter.dart';

class _Editor extends Mock implements AgentEditorController {}

void main() {
  test(
    'uncertain copy survives guard recreation and stays account scoped',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      await const CopyGuard('one').begin();
      expect(await CopyGuard('one').pending(), isTrue);
      expect(await CopyGuard('two').pending(), isFalse);
      await expectLater(CopyGuard('one').begin(), throwsStateError);
      await CopyGuard('one').clear();
      expect(await CopyGuard('one').pending(), isFalse);
    },
  );
  test('Seed keeps native settings only within its own provider', () {
    final draft = AgentDraft.fromRole(
      AgentRole.fromJson({
        'id': 'demo',
        'name': '演示',
        'agent_config': {'prompt': '示例'},
        'service_config': {
          'config': {
            'tts': {
              'provider': 've-seed-tts-2',
              'provider_params': {
                'model': 'seed-tts-2.0',
                'audio': {
                  'voice_type': 'v',
                  'speech_rate': -15,
                  'pitch_rate': 2,
                  'extra': true,
                },
                'custom': true,
              },
            },
          },
        },
      }),
    );
    expect(draft.rate, -15);
    expect(draft.voiceId, 'v');
    Map tts(AgentDraft d) =>
        (d.toRoleInput().serviceConfig['config'] as Map)['tts'] as Map;
    expect(tts(draft)['provider_params']['audio']['extra'], true);
    expect(draft.copyWith(rate: 0.5).validate(), contains('rate'));
    final ali = draft.copyWith(voiceModel: 'cosyvoice-v3', rate: 1, pitch: 1);
    expect(tts(ali)['provider'], 'ali-tts');
    expect(tts(ali)['provider_params'], isNot(contains('custom')));
  });

  test(
    'switching provider discards old options, keeps plugin and welcome settings',
    () {
      final source = AgentRole.fromJson({
        'id': 'demo',
        'name': '示例',
        'agent_config': {
          'prompt': '示例',
          'device_plugins': ['light'],
        },
        'service_config': {
          'config': {
            'llm': {
              'provider': 'ali-llm',
              'provider_params': {'model': 'qwen3.5-flash', 'old': true},
            },
          },
        },
      });
      final saved = AgentDraft.fromRole(source)
          .copyWith(
            model: 'doubao-seed-2-0-mini-260428',
            video: true,
            randomWelcome: true,
            welcomeText: '示例提示',
          )
          .toRoleInput();
      expect((saved.serviceConfig['config'] as Map)['llm'], {
        'provider': 'doubao',
        'provider_params': {'model': 'doubao-seed-2-0-mini-260428'},
      });
      expect(saved.agentConfig['video'], {'enable': true});
      expect(saved.agentConfig['welcome_prompt'], '示例提示');
      expect(saved.agentConfig['device_plugins'], ['light']);
    },
  );
  testWidgets('select a type, keep prompt, restore default and create plugin', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((o) {
        requests.add(o);
        return (
          statusCode: 200,
          body: {
            'code': 200,
            'msg': 'ok',
            'data': {
              'items': [
                {
                  'id': 'demo',
                  'name': '阅读助手',
                  'prompt': '给出阅读建议',
                  'voice_id': 'v',
                  'voice_model': 'cosyvoice-v3',
                  'revision': 3,
                },
              ],
            },
          },
        );
      });
    var draft = AgentDraft.newRole().copyWith(prompt: '自定义');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient(dio))],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () async {
                      draft =
                          await Navigator.push<AgentDraft>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RoleTypes(
                                draft: draft,
                                voices: [
                                  AgentVoice(
                                    id: 'v',
                                    name: '声音示例',
                                    model: 'cosyvoice-v3',
                                    languages: [],
                                    sampleUrl: null,
                                  ),
                                ],
                                controller: _Editor(),
                              ),
                            ),
                          ) ??
                          draft;
                    },
                    child: const Text('类型'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push<bool>(
                      context,
                      MaterialPageRoute(builder: (_) => const PluginEditor()),
                    ),
                    child: const Text('插件'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String s) async {
      await tester.ensureVisible(find.text(s).last);
      await tester.tap(find.text(s).last);
      await tester.pumpAndSettle();
    }

    await tap('类型');
    await tap('阅读助手');
    await tap('保留我的设定');
    expect(draft.prompt, '自定义');
    expect(draft.toRoleInput().userParams['role_type_revision'], 3);
    await tap('类型');
    await tap('恢复默认设定');
    await tap('恢复默认');
    expect(draft.prompt, '给出阅读建议');
    await tap('插件');
    await tap('保存设备插件');
    expect(requests.where((r) => r.method == 'POST'), isEmpty);
    await tester.enterText(find.byType(TextFormField).first, '示例');
    await tester.enterText(find.byType(TextFormField).last, 'demo_action');
    await tester.tap(find.text('添加参数').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(3), 'mode');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('修改尚未保存'), findsOneWidget);
    await tap('取消');
    expect(find.text('mode'), findsOneWidget);
    await tap('保存设备插件');
    expect(requests.last.path, '/v1/ai/plugins');
    expect((requests.last.data as Map)['input_params'].single, {
      'name': 'mode',
      'type': 'string',
    });
    await tap('插件');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('修改尚未保存'), findsNothing);
    await tap('插件');
    await tester.tap(find.text('添加参数').first);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('放弃修改');
    expect(find.text('插件'), findsOneWidget);
    expect(requests.where((r) => r.method == 'POST'), hasLength(1));
  });
}
