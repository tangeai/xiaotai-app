import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/agents/role_import.dart';
import 'package:thingconnect/features/devices/recognition_media.dart';
import 'package:thingconnect/features/live/control_editor.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  testWidgets('import requires preview, explicit resource removal and save', (
    tester,
  ) async {
    const document = '{"version":1,"role":{"name":"练习"}}';
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requests.add(options);
        return (
          statusCode: 200,
          body: <String, Object?>{
            'code': 200,
            'msg': 'ok',
            'data': {
              'name': '练习',
              if (requests.length == 1)
                'resource_issues': [
                  {'kind': 'kb', 'id': 'index', 'name': '缺失资源'},
                ],
              if (requests.length == 3) 'id': 'new',
            },
          },
        );
      });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roleDocumentProvider.overrideWithValue(() async => document),
          apiClientProvider.overrideWithValue(ApiClient(dio)),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<String>(
                  builder: (_) => const RoleImport(taken: {}),
                ),
              ),
              child: const Text('进入'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tap('进入');
    await tap('选择 JSON 文件');
    expect(requests, isEmpty);
    await tap('导入到草稿');
    expect(requests.single.path, '/v1/ai/roles/import/preview');
    expect(find.text('保存'), findsNothing);
    await tap('缺失资源');
    await tap('移除所选关联并校验');
    await tap('移除');
    expect(requests.last.data['remove_resources'], [
      {'kind': 'kb', 'id': 'index'},
    ]);
    await tap('保存');
    expect(requests.length, 3);
    expect(requests.last.path, '/v1/ai/roles/import');
    expect(requests.last.data['document'], document);
    expect(requests.last.data['edits'], [
      {
        'path': ['name'],
        'value': '练习副本',
      },
    ]);
    expect(find.text('进入'), findsOneWidget);
  });

  test('versioned role JSON accepts only documented credential paths', () {
    String file(List<String> fields) => jsonEncode({
      'version': 1,
      'role': {'name': 'demo'},
      'credential_fields': fields,
    });
    expect(
      roleCredentials(file(credentialLabels.keys.toList())),
      credentialLabels.keys,
    );
    expect(() => roleCredentials(file(['/invalid'])), throwsFormatException);
    expect(() => roleCredentials('{"version":2}'), throwsFormatException);
    expect(() => roleCredentials('A' * (roleLimit + 1)), throwsFormatException);
    expect(copyName('角色', {'角色副本'}), '角色副本2');
  });
  test('control overrides retain only modified slots and direction values', () {
    const base = {
      'default_collapsed': true,
      'dpad': {
        'values': {'up': 'up', 'left': 'left'},
      },
      'center': {'visible': true},
      'keys': [
        {'slot': 'k1', 'field': 'one'},
        {'slot': 'k2', 'field': 'two'},
      ],
    };
    final patch = controlPatch({
      ...base,
      'keys': [
        {'slot': 'k2', 'field': 'two'},
        {'slot': 'k1', 'field': 'test'},
      ],
      'dpad': {
        'values': {'up': 'move', 'left': 'left'},
      },
    }, base);
    expect(patch, {
      'dpad': {
        'values': {'up': 'move'},
      },
      'center': {},
      'keys': [
        {'slot': 'k1', 'field': 'test'},
      ],
    });
  });
  test('expired or insecure media links are rejected', () {
    expect(
      () => signedMediaUri({
        'url': 'https://example.com/a',
        'expires_at': '2001-01-01',
      }),
      throwsFormatException,
    );
    expect(
      () => signedMediaUri({
        'url': 'http://example.com/a',
        'expires_at': '2099-01-01',
      }),
      throwsFormatException,
    );
    expect(
      signedMediaUri({
        'url': 'https://example.com/a',
        'expires_at': '2099-01-01',
      }).host,
      'example.com',
    );
  });
  testWidgets(
    'recognition audio and PDF controls follow capability, expiry and ASR status',
    (tester) async {
      Widget page(bool enabled, bool available) => ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: RecognitionMedia(
              path: '/record',
              detail: {
                'capabilities': {
                  'playback_enabled': enabled,
                  'export_pdf_enabled': enabled,
                  'download_audio_enabled': enabled,
                },
                'media': [
                  {
                    'role': 'source',
                    'media_type': 'audio',
                    'media_id': 1,
                    'available': available,
                  },
                ],
                'task': {
                  'pipeline': 'audio_asr_llm',
                  'results': [
                    {
                      'asr': {'status': available ? 'succeeded' : 'failed'},
                    },
                  ],
                },
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(false, true));
      expect(find.text('播放原声'), findsNothing);
      expect(find.text('导出 PDF'), findsNothing);
      await tester.pumpWidget(page(true, true));
      for (final text in ['播放原声', '导出 PDF', '导出原声']) {
        expect(find.text(text), findsOneWidget);
      }
      await tester.pumpWidget(page(true, false));
      expect(find.text('原声已过期或不可用'), findsOneWidget);
      expect(find.text('导出 PDF'), findsNothing);
    },
  );
  testWidgets(
    'viewing and exporting source images require distinct permissions',
    (tester) async {
      Widget page(bool download) => ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: RecognitionMedia(
              path: '/record',
              detail: {
                'capabilities': {
                  'view_media_enabled': !download,
                  'download_media_enabled': download,
                },
                'media': [
                  {
                    'role': 'source',
                    'media_type': 'image',
                    'media_id': 1,
                    'available': true,
                  },
                ],
                'task': {'pipeline': 'image_batch_llm'},
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(page(false));
      expect(find.bySemanticsLabel('查看原图 1'), findsOneWidget);
      expect(find.text('原图'), findsNothing);
      await tester.pumpWidget(page(true));
      expect(find.bySemanticsLabel('查看原图 1'), findsNothing);
      expect(find.text('原图'), findsOneWidget);
    },
  );

  testWidgets(
    'gallery signs only the selected media with the requested disposition',
    (tester) async {
      final calls = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((request) {
          calls.add(request);
          return (statusCode: 403, body: {'code': 40300, 'msg': 'denied'});
        });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiClientProvider.overrideWithValue(ApiClient(dio))],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RecognitionMedia(
                  path: '/record',
                  detail: {
                    'capabilities': {
                      'view_media_enabled': true,
                      'download_media_enabled': true,
                    },
                    'media': [
                      for (final n in [1, 2, 3])
                        {
                          'role': 'source',
                          'media_type': 'image',
                          'media_id': n,
                          'seq': n,
                          'available': true,
                          if (n == 3) 'expires_at': '2000-01-01',
                        },
                    ],
                    'task': {'pipeline': 'image_batch_llm'},
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(find.text('#3'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(find.text('#2'));
      await tester.pumpAndSettle();
      expect(calls.single.path, '/record/media/2/url');
      expect(calls.single.queryParameters, {'disposition': 'inline'});
      expect(find.textContaining('查看失败'), findsOneWidget);
      await tester.tap(find.text('原图').first);
      await tester.pumpAndSettle();
      expect(calls.last.path, '/record/media/1/url');
      expect(calls.last.queryParameters, {'disposition': 'attachment'});
      expect(find.textContaining('导出失败'), findsOneWidget);
    },
  );
}
