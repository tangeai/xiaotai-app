import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/agents/agent_models.dart';

void main() {
  test('preserves unknown nested config and emits explicit ali_rag null', () {
    final role = AgentRole.fromJson(<String, Object?>{
      'id': 'role-1',
      'name': '助手',
      'avatar': '🤖',
      'agent_config': <String, Object?>{
        'prompt': 'help',
        'ali_rag': <String, Object?>{
          'index_id': 'index-1',
          'future_rag_field': <String, Object?>{'enabled': true},
        },
        'future_agent_field': <Object?>[
          1,
          <String, Object?>{'nested': 'kept'},
        ],
      },
      'service_config': <String, Object?>{
        'config': <String, Object?>{
          'tts': <String, Object?>{
            'provider_params': <String, Object?>{
              'voice': 'voice-1',
              'rate': 0.5,
              'pitch': 2.0,
              'future_tts_field': 'kept',
            },
          },
        },
        'future_service_field': true,
      },
      'user_params': <String, Object?>{
        'description': 'description',
        'future_user_field': 42,
      },
    });

    final json = role.toInput().withKnowledgeIndex(null).toJson();
    final agentConfig = json['agent_config']! as Map<String, Object?>;
    final serviceConfig = json['service_config']! as Map<String, Object?>;
    final userParams = json['user_params']! as Map<String, Object?>;

    expect(agentConfig.containsKey('ali_rag'), isTrue);
    expect(agentConfig['ali_rag'], isNull);
    expect(agentConfig['future_agent_field'], isA<List<Object?>>());
    expect(serviceConfig['future_service_field'], isTrue);
    expect(userParams['future_user_field'], 42);
  });

  test('validates rate and pitch inclusively from 0.5 through 2.0', () {
    RoleInput inputWith({required Object rate, required Object pitch}) {
      return RoleInput(
        name: '助手',
        agentConfig: const <String, Object?>{},
        serviceConfig: <String, Object?>{
          'config': <String, Object?>{
            'tts': <String, Object?>{
              'provider_params': <String, Object?>{
                'rate': rate,
                'pitch': pitch,
              },
            },
          },
        },
        userParams: const <String, Object?>{},
      );
    }

    expect(() => inputWith(rate: 0.5, pitch: 2), returnsNormally);
    expect(() => inputWith(rate: 0.49, pitch: 1), throwsFormatException);
    expect(() => inputWith(rate: 1, pitch: 2.01), throwsFormatException);
    expect(() => inputWith(rate: 'fast', pitch: 1), throwsFormatException);
    expect(
      inputWith(rate: 1, pitch: 1).toJson()['agent_config'],
      containsPair('ali_rag', null),
    );
  });

  test('rejects illegal top-level model shapes', () {
    expect(() => AgentRole.fromJson(<Object?>[]), throwsFormatException);
    expect(() => RoleInput.fromJson('invalid'), throwsFormatException);
    expect(() => DeviceRoleBinding.fromJson(null), throwsFormatException);
    expect(
      () => AgentVoice.fromJson(<String, Object?>{}),
      throwsFormatException,
    );
  });

  test('parses voice fields and only accepts HTTPS preview URLs', () {
    final httpsVoice = AgentVoice.fromJson(<String, Object?>{
      'id': 'voice-1',
      'name': 'Voice',
      'languages': <String>['zh-CN', 'en-US'],
      'sample_url': 'https://example.com/sample.mp3',
    });
    final httpVoice = AgentVoice.fromJson(<String, Object?>{
      'id': 'voice-2',
      'name': 'Voice 2',
      'languages': <String>['zh-CN'],
      'sample_url': 'http://example.com/sample.mp3',
    });

    expect(httpsVoice.languages, <String>['zh-CN', 'en-US']);
    expect(httpsVoice.hasHttpsSample, isTrue);
    expect(httpVoice.hasHttpsSample, isFalse);
  });

  test('allows optional voice fields to be absent', () {
    final voice = AgentVoice.fromJson(<String, Object?>{
      'id': 'voice-1',
      'name': 'Voice',
    });

    expect(voice.languages, isEmpty);
    expect(voice.sampleUrl, isNull);
    expect(voice.hasHttpsSample, isFalse);
  });
}
