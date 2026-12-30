import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/rtc/tirtc_session.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_services.dart';
import 'package:thingconnect/features/live/hardware_controls.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  const origin = 'https://example.com';
  final token = 'A' * 43;
  test(
    'only the configured share origin and complete invitation are accepted',
    () {
      for (final path in ['/device-share#', '/device-share/qr/open#']) {
        expect(invitationToken('$origin$path$token', origin), token);
        expect(invitationToken('$origin.fake$path$token', origin), isNull);
        expect(invitationToken('$origin$path$token&x', origin), isNull);
      }
      expect(scannedId('https://example.com/?device_id=abc%2D12'), 'ABC-12');
      expect(scannedId('https://example.com/?id=%'), isNull);
    },
  );
  test(
    'share operations, revisioned recognition and conversation references use server contracts',
    () async {
      final requests = <RequestOptions>[];
      final dio = Dio(BaseOptions(baseUrl: origin))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          requests.add(options);
          return (
            statusCode: 200,
            body: <String, Object?>{
              'code': 200,
              'msg': 'ok',
              'data': options.path == sharesPath
                  ? [
                      {'share_id': 'g', 'device_id': 'demo'},
                    ]
                  : <String, Object?>{},
            },
          );
        });
      final service = DeviceServices(ApiClient(dio));
      expect((await service.shared()).single.shared, isTrue);
      await service.claim(token);
      expect(requests.last.path, '$sharesPath/claim');
      expect(requests.last.data, {'token': token});
      await service.removeShare('a', received: true);
      await service.removeShare('b', received: false, claimed: true);
      await service.removeShare('c', received: false);
      expect(requests.skip(2).map((e) => e.path), [
        '$sharesPath/received/a',
        '$sharesPath/grants/b',
        '$sharesPath/invites/c',
      ]);
      final schemes = List.generate(
        9,
        (i) => {'scheme_id': 'demo-$i', 'scheme_version': 1},
      );
      final before = requests.length;
      await expectLater(
        service.saveRecognition('demo', schemes, 2),
        throwsFormatException,
      );
      expect(requests, hasLength(before));
      await service.saveRecognition('demo', schemes.sublist(0, 8), 2);
      expect((requests.last.data as Map)['schemes'], schemes.sublist(0, 8));
      const item = {'scheme_id': 's', 'scheme_version': 1};
      await expectLater(
        service.saveRecognition('demo', [item, item], 2),
        throwsFormatException,
      );
      await service.saveRecognition('demo', [item], 2);
      expect(requests.last.data, {
        'expected_revision': 2,
        'enabled': true,
        'schemes': [item],
      });
      const entry = {'id': 'a', 'reference': 'demo-ref'};
      await service.messages('demo', entry);
      await service.deleteConversation('demo', entry);
      for (final r in requests.reversed.take(2)) {
        expect(r.headers['X-Conversation-Reference'], 'demo-ref');
        expect(r.uri.query, isEmpty);
      }
    },
  );
  test(
    'watch lease requires a grant and accepts only positive acknowledgement',
    () {
      final payload = {
        'token': 'test',
        'app_id': 'test',
        'profiles': {
          'stream': {'watch_lease_v1': true},
        },
      };
      expect(() => RtcToken.fromJson(payload), throwsFormatException);
      expect(
        RtcToken.fromJson({...payload, 'watch_grant': 'demo'}).watchGrant,
        'demo',
      );
      expect(admissionAccepted(utf8.encode('{"ok":true}')), isTrue);
      expect(admissionAccepted(utf8.encode('{"ok":false}')), isFalse);
      expect(admissionAccepted([255]), isFalse);
    },
  );
  testWidgets('hold pings stop on pointer cancellation and disabled state', (
    tester,
  ) async {
    final sent = <String>[];
    final keys = HardwareKey.parse({
      'keys': [
        {
          'slot': 'k1',
          'label': '转动',
          'field': 'motor',
          'mode': 'hold',
          'value': 'run',
          'visible': true,
        },
      ],
    });
    Widget panel(bool enabled) => MaterialApp(
      home: Scaffold(
        body: HardwarePanel(
          keys: keys,
          collapsed: false,
          enabled: enabled,
          send: (key, action) {
            sent.add(action);
            return true;
          },
        ),
      ),
    );
    await tester.pumpWidget(panel(true));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('转动')),
    );
    await tester.pump(const Duration(milliseconds: 251));
    await gesture.cancel();
    await tester.pump(const Duration(seconds: 1));
    expect(sent, ['hold_start', 'hold_ping', 'hold_stop']);
    final second = await tester.startGesture(tester.getCenter(find.text('转动')));
    await tester.pumpWidget(panel(false));
    await second.up();
    await tester.pump(const Duration(seconds: 1));
    expect(sent.skip(3), ['hold_start', 'hold_stop']);
  });

  testWidgets(
    'record detail loads ASR segments only when expanded and continues by cursor',
    (tester) async {
      final dio = Dio(BaseOptions(baseUrl: origin));
      final cursors = <Object?>[];
      dio.httpClientAdapter = StubHttpClientAdapter((options) {
        final Json data;
        if (options.path == recordsPath) {
          data = {
            'items': [
              {'device_id': 'demo', 'public_id': 'qa', 'status': 'succeeded'},
            ],
          };
        } else if (options.path == '$recordsPath/qa') {
          data = {
            'task': {
              'results': [
                {
                  'asr': {'status': 'succeeded'},
                  'name': '测试',
                  'result': {'summary': '测试摘要'},
                },
              ],
            },
          };
        } else {
          expect(options.path, '$recordsPath/qa/segments');
          cursors.add(options.queryParameters['cursor']);
          data = {
            'items': [
              {'content': '段落${cursors.length}'},
            ],
            'next_cursor': cursors.length == 1 ? 22 : null,
          };
        }
        return (
          statusCode: 200,
          body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': data},
        );
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceServicesProvider.overrideWithValue(
              DeviceServices(ApiClient(dio)),
            ),
          ],
          child: const MaterialApp(home: ActivityPage.records()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('demo · 已完成'));
      await tester.pumpAndSettle();
      expect(cursors, isEmpty);
      await tester.tap(find.text('转写原文'));
      await tester.pumpAndSettle();
      expect(find.text('段落1'), findsOneWidget);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('段落2'), findsOneWidget);
      expect(cursors, [null, 22]);
      expect(find.text('加载更多'), findsNothing);
    },
  );
}
