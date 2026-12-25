import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/devices/device_sharing.dart';
import 'package:thingconnect/features/devices/reminders.dart';
import '../../helpers/stub_http_client_adapter.dart';

void main() {
  test('record size, duration and local clock formatting match the client', () {
    expect(recordBytes(null), '');
    expect(recordBytes(1023), '1023 B');
    expect(recordBytes(1536), '1.5 KB');
    expect(recordBytes(1048576), '1.0 MB');
    expect(recordClock(61001), '01:01');
    expect(recordClock(3661001), '01:01:01');
    final t = DateTime(2026, 1, 3, 4, 5, 6);
    expect(
      recordStamp(t.millisecondsSinceEpoch ~/ 1000),
      '2026-01-03 04:05:06',
    );
    expect(recordStamp(t.toUtc().toIso8601String()), '2026-01-03 04:05:06');
    expect(historyStamp('invalid'), '时间未知');
  });

  testWidgets(
    'recognition respects private schemes and older alarm permissions',
    (tester) async {
      const sound = {'scheme_id': 'sound', 'scheme_version': 1, 'name': '声音测试'};
      const privateMeeting = {
        'scheme_id': 'meeting',
        'scheme_version': 3,
        'pipeline': 'audio_asr_llm',
        'owner_only': true,
        'name': '专属纪要',
      };
      const image = {
        'scheme_id': 'image',
        'scheme_version': 2,
        'pipeline': 'image_batch_llm',
        'name': '图片测试',
      };
      final requests = <RequestOptions>[];
      bool? isOwner;
      var alarmDenied = true;
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((request) {
          requests.add(request);
          final denied = alarmDenied && request.path.endsWith('/alarm');
          final data = switch (request.path.split('/').last) {
            'types' => [sound, privateMeeting, image],
            'alarm' => {'interval_seconds': 60},
            'alert' => {'device_id': 'DEMO', 'label_text': '识别标签'},
            _ => {
              'is_owner': ?isOwner,
              'policy': {'enabled': true, 'revision': 7},
              'schemes': [sound, privateMeeting],
              'usage': {'audio_seconds': 45, 'image_count': 2},
            },
          };
          return (
            statusCode: denied ? 403 : 200,
            body: {'code': denied ? 40300 : 200, 'data': data},
          );
        });
      Future<void> open(Widget page) async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [apiClientProvider.overrideWithValue(ApiClient(dio))],
            child: MaterialApp(home: page),
          ),
        );
        await tester.pumpAndSettle();
      }

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await open(const AlertPage(reference: 'alert'));
      await tester.tap(find.text('调整提醒设置'));
      await tester.pumpAndSettle();
      expect(find.text('AI 会议纪要'), findsNothing);
      expect(find.text('45 / 36000 秒'), findsOneWidget);
      expect(find.text('2 / 300 张'), findsOneWidget);
      await tester.tap(find.text('异常提醒'));
      await tester.pumpAndSettle();
      expect(find.textContaining('没有操作权限'), findsOneWidget);
      expect(find.text('保存间隔'), findsNothing);
      alarmDenied = false;
      await tester.tap(find.text('重新加载'));
      await tester.pumpAndSettle();
      expect(find.text('保存间隔'), findsOneWidget);
      await tester.tap(find.text('图片测试'));
      await tester.pumpAndSettle();
      final save = requests.singleWhere((r) => r.method == 'PUT');
      expect(save.path, recognitionPath('DEMO'));
      expect(save.data, {
        'expected_revision': 7,
        'enabled': true,
        'schemes': [
          {'scheme_id': 'sound', 'scheme_version': 1},
          {'scheme_id': 'image', 'scheme_version': 2},
        ],
      });
      isOwner = false;
      await open(const RecognitionPage('DEMO', shared: false));
      expect(find.text('AI 会议纪要'), findsNothing);
      isOwner = true;
      await open(const RecognitionPage('DEMO', shared: false));
      expect(find.text('2. 专属纪要'), findsOneWidget);
    },
  );

  for (final width in [320, 375, 390, 430]) {
    testWidgets('map navigation and requests at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width.toDouble(), 812);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String current = 'sound';
      bool conflict = false, longList = false, failRead = false;
      final requests = <RequestOptions>[];
      final schemes = [
        for (final i in [1, 2])
          {
            'scheme_id': 's$i',
            'name': '声音 $i',
            'description': '示例环境声音提示',
            'scheme_version': 1,
          },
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
                if (longList)
                  for (int i = 1; i <= 9; i++)
                    {
                      'id': 'row$i',
                      'reference': 'sample',
                      'started_at': '2026-12-24 16:00:0$i',
                    },
                {
                  'id': 'conversation',
                  'reference': 'demo',
                  'started_at': o.queryParameters['page'] == 1
                      ? '2026-12-24 16:00:00'
                      : '2026-12-23 16:00:00',
                },
              ],
            },
            'conversation' => {
              'items': [
                {
                  'role': 'user',
                  'content': '示例提问',
                  'time': '2026-12-24 16:00:02',
                },
              ],
            },
            'records' => {
              'items': [
                {
                  'public_id': current,
                  'created_at': '2026-12-24T16:00:00',
                  'pipeline':
                      o.queryParameters['pipeline'] ??
                      (current == 'image'
                          ? 'image_batch_llm'
                          : current == 'meeting'
                          ? 'audio_asr_llm'
                          : 'audio_direct'),
                  'duration_ms': 65000,
                  'file_bytes': 1536,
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
                'scheme_version': 2,
                'name': '会议',
                'description': '将录音转写并生成纪要',
                'pipeline': 'audio_asr_llm',
              },
              {
                'scheme_id': 'picture',
                'scheme_version': 3,
                'name': '图片',
                'description': '识别图片中的内容',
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
              'code': failRead && o.path.endsWith('/conversation')
                  ? 40300
                  : conflict && o.method == 'PUT'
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
      expect(find.textContaining('仅向可信任的人'), findsOneWidget);
      expect(find.textContaining('新的会议纪要和识图记录'), findsOneWidget);
      expect(find.textContaining('订阅异常提醒'), findsOneWidget);
      expect(find.text('保存二维码').hitTestable(), findsOneWidget);
      await open(const ActivityPage.conversations('DEMO'));
      await tap('下一页');
      expect(find.text('2026-12-24 16:00:00'), findsNothing);
      await tap('上一页');
      await tap('2026-12-24 16:00:00');
      await tap('删除会话');
      await tap('取消');
      expect(find.text('示例提问'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tap('返回列表');
      expect(find.text('下一页'), findsOneWidget);
      expect(requests.where((r) => r.method == 'DELETE'), isEmpty);
      longList = true;
      failRead = true;
      tester.view.physicalSize = Size(width.toDouble(), 360);
      await open(const ActivityPage.conversations('DEMO'));
      await tester.scrollUntilVisible(find.text('2026-12-24 16:00:00'), 180);
      await tester.pumpAndSettle();
      final scroll = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      expect(scroll.pixels, greaterThan(0));
      final offset = scroll.pixels;
      await tester.tap(find.text('2026-12-24 16:00:00'));
      await tester.pumpAndSettle();
      expect(find.text('重试读取'), findsOneWidget);
      failRead = false;
      await tap('重试读取');
      expect(find.text('示例提问'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('示例提问'), findsNothing);
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
        offset,
      );
      expect(requests.last.path, endsWith('/conversation'));
      tester.view.physicalSize = Size(width.toDouble(), 812);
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
      await tap('筛选');
      expect(find.text('录音时长'), findsNothing);
      await tap('收起');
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
      await tap('查看识别记录');
      await tap('会议纪要');
      expect(requests.last.queryParameters['device_id'], 'DEMO');
      expect(requests.last.queryParameters['pipeline'], 'audio_asr_llm');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap('会议');
      expect((requests.last.data as Map)['schemes'].last, {
        'scheme_id': 'meeting',
        'scheme_version': 2,
      });
      await tap('图片');
      expect((requests.last.data as Map)['schemes'].last, {
        'scheme_id': 'picture',
        'scheme_version': 3,
      });
      await tester.scrollUntilVisible(
        find.text('异常提醒'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tap('异常提醒');
      expect(find.textContaining('请在微信小程序中授权'), findsOneWidget);
      await tap('5 分钟');
      await tap('保存间隔');
      expect(requests.last.path, '/v1/push/user/preferences/DEMO/alarm');
      expect(requests.last.data, {'interval_seconds': 300});
      await tester.scrollUntilVisible(
        find.text('会议录音累计时长'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await open(const RecognitionPage('DEMO', shared: true));
      await tap('排序');
      await tester.tap(find.byTooltip('调整顺序').first);
      await tester.pumpAndSettle();
      await tap('下移一位');
      expect((requests.last.data as Map)['schemes'].first['scheme_id'], 's2');
      await tap('完成');
      conflict = true;
      await tester.tap(find.byType(SwitchListTile).first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('载入最新设置'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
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
