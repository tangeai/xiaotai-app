import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/agents/agent_models.dart';
import 'package:thingconnect/features/agents/agent_repository.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test('uses the frozen role, binding, and voice API contract', () async {
    final requests = <RequestOptions>[];
    final roleJson = <String, Object?>{
      'id': 'role-1',
      'name': '助手',
      'avatar': '',
      'agent_config': <String, Object?>{
        'prompt': 'help',
        'ali_rag': null,
        'unknown': <String, Object?>{'kept': true},
      },
      'service_config': <String, Object?>{
        'config': <String, Object?>{
          'tts': <String, Object?>{
            'provider_params': <String, Object?>{'rate': 1.0, 'pitch': 1.0},
          },
        },
      },
      'user_params': <String, Object?>{'description': 'desc'},
    };
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requests.add(options);
        final data = switch ((options.method, options.path)) {
          ('GET', '/v1/ai/roles') => <String, Object?>{
            'items': <Object?>[roleJson],
          },
          ('GET', '/v1/ai/roles/default') ||
          ('GET', '/v1/ai/roles/role-1') ||
          ('POST', '/v1/ai/roles') ||
          ('PUT', '/v1/ai/roles/role-1') => roleJson,
          ('GET', '/v1/ai/device/device-1/role') => <String, Object?>{
            'default_role_id': 'default-role',
            'role_id': 'role-1',
          },
          ('GET', '/v1/ai/voices') => <String, Object?>{
            'items': <Object?>[
              <String, Object?>{
                'id': 'voice-1',
                'name': 'Voice',
                'languages': <String>['zh-CN'],
                'sample_url': 'https://example.com/sample.mp3',
              },
            ],
          },
          _ => null,
        };
        return (
          statusCode: 200,
          body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': data},
        );
      });
    final repository = ApiAgentRepository(ApiClient(dio));
    final input = AgentRole.fromJson(roleJson).toInput();

    expect(await repository.listRoles(), hasLength(1));
    expect((await repository.getDefaultRole()).id, 'role-1');
    expect((await repository.getRole('role-1')).id, 'role-1');
    expect((await repository.createRole(input)).id, 'role-1');
    expect((await repository.updateRole('role-1', input)).id, 'role-1');
    await repository.deleteRole('role-1');
    expect((await repository.getBinding('device-1')).effectiveRoleId, 'role-1');
    await repository.bindRole('device-1', 'role-1');
    await repository.restoreDefaultRole('device-1');
    expect(await repository.listVoices(language: ' zh-CN '), hasLength(1));

    expect(
      requests.map((request) => '${request.method} ${request.path}'),
      <String>[
        'GET /v1/ai/roles',
        'GET /v1/ai/roles/default',
        'GET /v1/ai/roles/role-1',
        'POST /v1/ai/roles',
        'PUT /v1/ai/roles/role-1',
        'DELETE /v1/ai/roles/role-1',
        'GET /v1/ai/device/device-1/role',
        'PUT /v1/ai/device/device-1/role',
        'DELETE /v1/ai/device/device-1/role',
        'GET /v1/ai/voices',
      ],
    );
    expect(requests.last.queryParameters, <String, Object?>{
      'language': 'zh-CN',
    });
    expect(
      Map<String, Object?>.from(requests[7].data! as Map),
      <String, Object?>{'role_id': 'role-1'},
    );
    final createBody = Map<String, Object?>.from(requests[3].data! as Map);
    expect(createBody['agent_config'], containsPair('unknown', isA<Map>()));
    expect(createBody['agent_config'], containsPair('ali_rag', null));
  });

  test('rejects list responses without data.items', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 200,
          body: <String, Object?>{
            'code': 200,
            'msg': 'ok',
            'data': <Object?>[],
          },
        ),
      );

    expect(
      () => ApiAgentRepository(ApiClient(dio)).listRoles(),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.kind,
          'kind',
          FailureKind.parsing,
        ),
      ),
    );
  });
}
