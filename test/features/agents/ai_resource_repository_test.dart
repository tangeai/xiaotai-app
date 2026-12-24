import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';
import 'package:thingconnect/features/agents/ai_resource_repository.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test(
    'uses frozen knowledge paths, full document sets, and upload file_id',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          requests.add(options);
          final data = switch ((options.method, options.path)) {
            ('GET', '/v1/ai/knowledge/indexes') => <String, Object?>{
              'items': <Object?>[
                <String, Object?>{'id': 'index-1', 'name': '知识库'},
              ],
            },
            ('GET', '/v1/ai/knowledge/indexes/index-1') => <String, Object?>{
              'id': 'index-1',
              'name': '知识库',
              'description': 'desc',
              'document_ids': <String>['doc-1'],
            },
            ('POST', '/v1/ai/knowledge/indexes') => <String, Object?>{
              'index_id': 'index-1',
            },
            ('GET', '/v1/ai/knowledge/indexes/index-1/documents') =>
              <String, Object?>{
                'items': <Object?>[
                  <String, Object?>{
                    'document_id': 'doc-1',
                    'name': 'fixture.txt',
                    'size': 7,
                  },
                ],
              },
            ('GET', '/v1/ai/knowledge/files') => <String, Object?>{
              'items': <Object?>[
                <String, Object?>{
                  'document_id': 'doc-1',
                  'name': 'fixture.txt',
                  'size': 7,
                },
              ],
            },
            ('POST', '/v1/ai/knowledge/files') => <String, Object?>{
              'file_id': 'doc-2',
            },
            _ => null,
          };
          return (
            statusCode: 200,
            body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': data},
          );
        });
      final repository = ApiAiResourceRepository(ApiClient(dio));
      final directory = await Directory.systemTemp.createTemp(
        'agent-repo-test-',
      );
      final fixture = File('${directory.path}/fixture.txt');
      await fixture.writeAsString('fixture');
      addTearDown(() => directory.delete(recursive: true));

      expect(await repository.listKnowledgeIndexes(), hasLength(1));
      expect((await repository.getKnowledgeIndex('index-1')).documentIds, [
        'doc-1',
      ]);
      expect(
        await repository.createKnowledgeIndex(
          name: ' 知识库 ',
          description: ' desc ',
        ),
        'index-1',
      );
      await repository.updateKnowledgeIndex(
        'index-1',
        name: ' 新名称 ',
        description: ' 新描述 ',
      );
      expect(await repository.listKnowledgeDocuments('index-1'), hasLength(1));
      expect(await repository.listKnowledgeFiles(), hasLength(1));
      final upload = await repository.uploadKnowledgeFile(fixture.path);
      expect(upload.fileId, 'doc-2');
      expect(upload.documentId, 'doc-2');
      await repository.setKnowledgeDocuments('index-1', <String>[
        'doc-1',
        'doc-2',
      ]);
      await repository.deleteKnowledgeFile('doc-2');
      await repository.deleteKnowledgeIndex('index-1');

      expect(requests.first.queryParameters, <String, Object?>{
        'page': 1,
        'page_size': 100,
      });
      expect(requests[4].queryParameters, <String, Object?>{
        'page': 1,
        'page_size': 100,
      });
      expect(requests[5].queryParameters, <String, Object?>{
        'page': 1,
        'page_size': 100,
      });
      expect(
        Map<String, Object?>.from(requests[3].data! as Map),
        <String, Object?>{'name': '新名称', 'description': '新描述'},
      );
      final uploadRequest = requests[6];
      expect(uploadRequest.data, isA<FormData>());
      final formData = uploadRequest.data! as FormData;
      expect(formData.files.single.key, 'file');
      expect(formData.files.single.value.filename, 'fixture.txt');
      expect(uploadRequest.contentType, startsWith('multipart/form-data'));
      expect(uploadRequest.receiveTimeout, const Duration(minutes: 2));
      expect(
        Map<String, Object?>.from(requests[7].data! as Map),
        <String, Object?>{
          'document_ids': <String>['doc-1', 'doc-2'],
        },
      );
    },
  );

  test(
    'supports MCP reads and writes without exposing plugin writers',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          requests.add(options);
          final data = switch ((options.method, options.path)) {
            ('GET', '/v1/ai/mcp/tools') => <String, Object?>{
              'items': <Object?>[
                <String, Object?>{'id': 'global-1', 'name': 'Global'},
              ],
            },
            ('GET', '/v1/ai/mcp/app-tools') => <String, Object?>{
              'items': <Object?>[
                <String, Object?>{'id': 'app-1', 'name': 'App'},
              ],
            },
            ('GET', '/v1/ai/mcp/tools/global-1') => <String, Object?>{
              'id': 'global-1',
              'name': 'Global',
              'description': 'readonly',
            },
            ('GET', '/v1/ai/mcp/app-tools/app-1') => <String, Object?>{
              'id': 'app-1',
              'app_id': 'app-current',
              'enabled': true,
              'config': <String, Object?>{
                'name': 'App',
                'description': 'custom',
                'url': 'https://example.com/mcp',
                'type': 'sse',
              },
            },
            ('POST', '/v1/ai/mcp/app-tools') ||
            ('PUT', '/v1/ai/mcp/app-tools/app-1') => <String, Object?>{
              'id': 'app-1',
              'app_id': 'app-current',
              'enabled': true,
              'config': <String, Object?>{
                'name': 'App',
                'description': 'custom',
                'url': 'https://example.com/mcp',
                'type': 'sse',
              },
            },
            ('GET', '/v1/ai/plugins') => <String, Object?>{
              'items': <Object?>[
                <String, Object?>{'id': 'plugin-1', 'name': 'Plugin'},
              ],
            },
            ('GET', '/v1/ai/plugins/plugin-1') => <String, Object?>{
              'name': 'Plugin',
              'action': 'do_it',
              'input_params': <Object?>[
                <String, Object?>{
                  'name': 'value',
                  'type': 'number',
                  'future_field': 'kept',
                },
              ],
              'return_params': <Object?>[],
            },
            _ => null,
          };
          return (
            statusCode: 200,
            body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': data},
          );
        });
      final repository = ApiAiResourceRepository(ApiClient(dio));
      final input = McpToolInput(
        name: 'App',
        url: 'https://example.com/mcp',
        description: 'custom',
        transportType: McpTransportType.sse,
        enabled: true,
        bearerToken: 'new-secret',
      );

      final tools = await repository.listMcpTools();
      expect(tools.map((tool) => tool.source), <McpToolSource>[
        McpToolSource.global,
        McpToolSource.application,
      ]);
      expect(
        (await repository.getMcpTool('global-1', global: true)).name,
        'Global',
      );
      final appTool = await repository.getMcpTool('app-1');
      expect(appTool.name, 'App');
      expect(appTool.isWritable, isTrue);
      await repository.createMcpTool(input);
      await repository.updateMcpTool('app-1', input);
      await repository.deleteMcpTool('app-1');
      expect(await repository.listPlugins(), hasLength(1));
      final plugin = await repository.getPlugin('plugin-1');
      expect(plugin.inputParams.single.type, 'number');
      expect(plugin.inputParams.single.rawFields['future_field'], 'kept');
      await repository.deletePlugin('plugin-1');

      final createBody = Map<String, Object?>.from(requests[4].data! as Map);
      final createConfig = Map<String, Object?>.from(
        createBody['config']! as Map,
      );
      expect(createConfig['type'], 'sse');
      expect(
        Map<String, Object?>.from(createConfig['authentication']! as Map),
        <String, Object?>{'type': 'BearerToken', 'bearer_token': 'new-secret'},
      );
      expect(
        requests
            .where((request) => request.path.startsWith('/v1/ai/plugins'))
            .map((request) => request.method),
        everyElement(isIn(<String>['GET', 'DELETE'])),
      );
    },
  );
}
