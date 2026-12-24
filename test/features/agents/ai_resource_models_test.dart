import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/agents/ai_resource_models.dart';

void main() {
  test(
    'keeps plugin reader tolerant to unknown parameter fields and types',
    () {
      final plugin = DevicePluginDetail.fromJson(<String, Object?>{
        'name': '开灯',
        'description': 'desc',
        'action': 'turn_on',
        'future_plugin_field': <String, Object?>{'kept': true},
        'input_params': <Object?>[
          <String, Object?>{
            'name': 'brightness',
            'type': 'future_numeric_type',
            'description': '亮度',
            'required': true,
            'default_value': '50',
            'future_param_field': <String>['kept'],
          },
        ],
        'return_params': <Object?>[],
      }, fallbackId: 'plugin-1');

      expect(plugin.id, 'plugin-1');
      expect(plugin.inputParams.single.type, 'future_numeric_type');
      expect(
        plugin.inputParams.single.rawFields['future_param_field'],
        <String>['kept'],
      );
      expect(plugin.rawFields['future_plugin_field'], isA<Map>());
    },
  );

  test('MCP list and debug strings never contain a bearer token', () {
    const token = 'super-secret-token';
    final summary = McpToolSummary.fromJson(<String, Object?>{
      'id': 'tool-1',
      'name': 'Tool',
    }, source: McpToolSource.application);
    final detail = McpToolDetail.fromJson(
      <String, Object?>{
        'id': 'tool-1',
        'enabled': true,
        'config': <String, Object?>{
          'name': 'Tool',
          'url': 'https://example.com/mcp',
          'authentication': <String, Object?>{
            'type': 'BearerToken',
            'bearer_token': token,
          },
        },
      },
      fallbackId: 'tool-1',
      source: McpToolSource.application,
    );
    final input = McpToolInput(
      name: 'Tool',
      url: 'https://example.com/mcp',
      description: 'desc',
      transportType: McpTransportType.sse,
      enabled: true,
      bearerToken: token,
    );

    expect(summary.toString(), isNot(contains(token)));
    expect(detail.toString(), isNot(contains(token)));
    expect(input.toString(), isNot(contains(token)));
    expect(
      ((input.toJson()['config']! as Map)['authentication']!
          as Map)['bearer_token'],
      token,
    );
  });

  test('MCP bearer writes require a non-empty newly supplied token', () {
    expect(
      () => McpToolInput(
        name: 'Tool',
        url: 'https://example.com/mcp',
        description: '',
        transportType: McpTransportType.streamableHttp,
        enabled: true,
        bearerToken: '   ',
      ),
      throwsFormatException,
    );
  });

  test('resource ownership discriminators fail closed for writers', () {
    final defaultIndex = KnowledgeIndex.fromJson(<String, Object?>{
      'id': 'default-index',
      'name': '平台知识库',
      'is_default': true,
    });
    final ownedTool = McpToolDetail.fromJson(
      <String, Object?>{
        'id': 'owned-tool',
        'app_id': 'app-current',
        'config': <String, Object?>{'name': '本人工具'},
      },
      fallbackId: 'owned-tool',
      source: McpToolSource.application,
    );
    final ambiguousTool = McpToolDetail.fromJson(
      <String, Object?>{
        'id': 'default-tool',
        'config': <String, Object?>{'name': '默认工具'},
      },
      fallbackId: 'default-tool',
      source: McpToolSource.application,
    );

    expect(defaultIndex.isDefault, isTrue);
    expect(ownedTool.isWritable, isTrue);
    expect(ambiguousTool.isWritable, isFalse);
  });

  test('rejects illegal top-level resource shapes', () {
    expect(() => KnowledgeIndex.fromJson(<Object?>[]), throwsFormatException);
    expect(() => KnowledgeDocument.fromJson(null), throwsFormatException);
    expect(() => KnowledgeUploadResult.fromJson('file'), throwsFormatException);
    expect(
      () => DevicePluginSummary.fromJson(<String, Object?>{}),
      throwsFormatException,
    );
  });

  test('allows optional knowledge document size to be absent', () {
    final document = KnowledgeDocument.fromJson(<String, Object?>{
      'document_id': 'doc-1',
      'name': 'fixture.txt',
    });

    expect(document.size, 0);
  });
}
