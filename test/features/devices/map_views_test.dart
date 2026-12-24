import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_sharing.dart';
import 'package:thingconnect/features/devices/reminders.dart';
import '../../helpers/stub_http_client_adapter.dart';

void main() {
  for (final width in [320, 375, 430]) {
    testWidgets('map navigation and requests at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 812);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String current = 'sound';
      bool conflict = false;
      final requests = <RequestOptions>[];
      final schemes = [
        for (final i in [1, 2])
          {'scheme_id': 's$i', 'name': '声音 $i', 'scheme_version': 1},
      ];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((o) {
          requests.add(o);
          final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 120;
          final data = switch (o.path.split('/').last) {
            'manage' => [
              {'id': 'i', 'expires_at': expiry},
              {'id': 'j', 'claimed': true},
            ],
            'invites' => {'token': 'A' * 43, 'expires_at': expiry},
            'conversations' => {
              'has_more': o.queryParameters['page'] == 1,
              'items': [
                {
                  'id': 'conversation',
                  'reference': 'demo',
                  'started_at': o.queryParameters['page'] == 1
                      ? '12 月 24 日'
                      : '12 月 23 日',
                },
              ],
            },
            'conversation' => {
              'items': [
                {'role': 'user', 'content': '示例提问'},
              ],
            },
            'records' => {
              'items': [
                {
                  'public_id': current,
                  'device_id': 'DEMO',
                  'status': 'succeeded',
                  'results': [
                    {
                      'result': {'summary': '**摘要**'},
                    },
                  ],
                },
              ],
            },
            'sound' => {
              'task': {
                'pipeline': 'audio_direct',
                'results': [
                  {
                    'name': '声音检测',
                    'status': 'succeeded',
                    'result': {'alarm': true, 'summary': '检测到异常声音'},
                  },
                ],
              },
            },
            'image' => {
              'task': {
                'pipeline': 'image_batch_llm',
                'question': '画面中有什么？',
                'results': [
                  {
                    'name': 'AI 识图',
                    'status': 'succeeded',
                    'result': {'summary': '书桌和台灯'},
                  },
                ],
              },
              'capabilities': {'view_media_enabled': true},
              'media': [
                for (final i in [1, 2, 3])
                  {
                    'role': 'source',
                    'media_type': 'image',
                    'available': i != 3,
                    'media_id': i,
                    'seq': i,
                    'width': 640,
                    'height': 480,
                    'file_bytes': 2048,
                  },
              ],
            },
            'meeting' => {
              'capabilities': {
                'playback_enabled': true,
                'export_pdf_enabled': true,
              },
              'media': [
                {
                  'role': 'source',
                  'media_type': 'audio',
                  'available': true,
                  'media_id': 1,
                },
              ],
              'task': {
                'pipeline': 'audio_asr_llm',
                'results': [
                  {
                    'name': '会议纪要',
                    'status': 'succeeded',
                    'summary_stage': {
                      'status': 'succeeded',
                      'output_schema': {'mode': 'rich_doc', 'fields': []},
                      'structured_result': {
                        'title': '工作例会',
                        'parts': [
                          {
                            'title': '项目进度',
                            'cards': [
                              {
                                'title': '计划',
                                'blocks': [
                                  {'type': 'paragraph', 'text': '核对**进度**'},
                                ],
                              },
                            ],
                          },
                        ],
                      },
                    },
                    'result': {'summary': '会议重点'},
                    'asr': {'status': 'succeeded'},
                  },
                ],
              },
            },
            'segments' => {
              'items': [
                {'content': '示例发言', 'start_ms': 2000, 'speaker_id': 1},
              ],
            },
            'types' => [
              ...schemes,
              {
                'scheme_id': 'meeting',
                'name': '会议',
                'pipeline': 'audio_asr_llm',
              },
              {
                'scheme_id': 'picture',
                'name': '图片',
                'pipeline': 'image_batch_llm',
              },
            ],
            'alarm' => {'interval_seconds': 300},
            'alert' => {'device_id': 'DEMO', 'label_text': '识别标签'},
            _ => {
              'policy': {'enabled': true, 'revision': 1},
              'schemes': schemes,
            },
          };
          return (
            statusCode: 200,
            body: {
              'code': conflict && o.method == 'PUT'
                  ? 40901
                  : o.path.endsWith('/claim')
                  ? 40401
                  : 200,
              'msg': 'ok',
              'data': data,
            },
          );
        });
      Future<void> open(Widget page) async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              apiClientProvider.overrideWithValue(ApiClient(dio)),
              appConfigProvider.overrideWithValue(
                AppConfig(
                  apiBaseUri: Uri.parse('https://example.com'),
                  httpLogEnabled: false,
                ),
              ),
            ],
            child: MaterialApp(theme: AppTheme.light, home: page),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      Future<void> share(bool manage) async {
        await open(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showSharingSheet(context, '示例设备', 'DEMO', manage: manage),
                child: const Text('打开'),
              ),
            ),
          ),
        );
        await tap('打开');
      }

      await share(true);
      expect(
        tester.getTopLeft(find.text('已分享给')).dy,
        lessThan(tester.getTopLeft(find.text('待领取的邀请')).dy),
      );
      await tap('撤销访问');
      await tap('取消');
      await tap('取消邀请');
      await tap('取消');
      expect(requests.length, 1);
      await open(ClaimPage(token: 'A' * 43));
      expect(find.textContaining('二维码已过期'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      await share(false);
      expect(find.textContaining('有效至'), findsOneWidget);
      await open(const ActivityPage.conversations('DEMO'));
      await tap('下一页');
      expect(find.text('12 月 24 日'), findsNothing);
      await tap('上一页');
      await tap('12 月 24 日');
      await tap('删除会话');
      await tap('取消');
      expect(find.text('示例提问'), findsOneWidget);
      await tap('返回列表');
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      await open(const RecognitionPage('DEMO', shared: false));
      await tap('排序');
      await tester.tap(find.byTooltip('调整顺序').first);
      await tester.pumpAndSettle();
      await tap('下移一位');
      expect((requests.last.data as Map)['schemes'].first['scheme_id'], 's2');
      await tap('完成');
      await tester.scrollUntilVisible(
        find.text('异常提醒'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tap('异常提醒');
      await tap('10 分钟');
      await tap('保存间隔');
      expect(requests.last.data, {'interval_seconds': 600});
      await open(const AlertPage(reference: 'alert'));
      expect(find.text('识别标签'), findsOneWidget);
      await open(const ActivityPage.records());
      await tap('会议纪要');
      expect(requests.last.queryParameters['pipeline'], 'audio_asr_llm');
      await tap('筛选');
      await tap('全部时长');
      await tap('不足 1 分钟');
      expect(
        requests
            .lastWhere((r) => r.path.endsWith('records'))
            .queryParameters['max_duration_ms'],
        59999,
      );
      await tap('清空筛选');
      await tap('收起');
      await tap('声音检测');
      expect(find.text('摘要'), findsOneWidget);
      await tap('DEMO · 已完成');
      expect(find.text('异常告警'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      current = 'image';
      await tap('识图');
      await tap('DEMO · 已完成');
      expect(find.text('提问 · 画面中有什么？'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      current = 'meeting';
      await tap('会议纪要');
      await tap('DEMO · 已完成');
      expect(find.text('项目进度'), findsOneWidget);
      expect(find.byTooltip('从此处播放'), findsNothing);
      await tap('转写原文');
      expect(find.text('示例发言'), findsOneWidget);
      expect(find.byTooltip('从此处播放'), findsOneWidget);
      await open(const RecognitionPage('DEMO', shared: true));
      expect(find.text('AI 识图'), findsNothing);
      expect(find.text('异常提醒'), findsNothing);
      await tap('排序');
      await tester.tap(find.byTooltip('调整顺序').first);
      await tester.pumpAndSettle();
      await tap('下移一位');
      expect((requests.last.data as Map)['schemes'].first['scheme_id'], 's2');
      await tap('完成');
      conflict = true;
      await tester.tap(find.byType(SwitchListTile).first);
      await tester.pumpAndSettle();
      expect(find.text('载入最新设置'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(find.byType(SwitchListTile).first)
            .onChanged,
        isNull,
      );
      conflict = false;
      await tap('载入最新设置');
      expect(
        tester
            .widget<SwitchListTile>(find.byType(SwitchListTile).first)
            .onChanged,
        isNotNull,
      );
      expect(
        summaryText(
          {
            'fields': [
              {'key': 'topic', 'label': '议题'},
            ],
          },
          {'topic': '讨论'},
        ),
        contains('【议题】'),
      );
    });
  }
}
