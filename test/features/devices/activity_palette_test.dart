import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/contacts/contact_page.dart';
import 'package:thingconnect/features/contacts/contact_repository.dart';
import 'package:thingconnect/features/devices/device_activity.dart';
import 'package:thingconnect/features/devices/device_repository.dart';

import '../../helpers/contact_fixtures.dart';
import '../../helpers/device_fixtures.dart';
import '../../helpers/mocks.dart';
import '../../helpers/stub_http_client_adapter.dart';

void main() {
  for (final width in [320, 390]) {
    for (final page in ['contacts', 'records', 'conversations']) {
      testWidgets('$page painted palette at $width', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(
          width.toDouble(),
          width == 320 ? 568 : 844,
        );
        addTearDown(tester.view.reset);
        final contacts = MockContactRepository();
        final devices = MockDeviceRepository();
        when(devices.getDevices).thenAnswer((_) async => [deviceFixture()]);
        when(
          () => contacts.getContacts('TIRZ00000001'),
        ).thenAnswer((_) async => [contactFixture(id: 11, remark: '门铃')]);
        when(contacts.getPendingContacts).thenAnswer((_) async => []);
        final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
          ..httpClientAdapter = StubHttpClientAdapter((request) {
            final data = switch (request.path.split('/').last) {
              'conversations' => {
                'items': [
                  {
                    'id': 'chat',
                    'reference': 'demo',
                    'started_at': '2026-12-24 16:00:00',
                  },
                ],
              },
              'chat' => {
                'items': [
                  {'role': 'user', 'content': '示例提问'},
                ],
              },
              'records' => {
                'items': [
                  {
                    'public_id': 'sound',
                    'device_id': 'DEMO',
                    'pipeline': 'audio_direct',
                    'status': 'succeeded',
                    'created_at': '2026-12-24T16:00:00',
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
                      'result': {'summary': '检测到异常声音'},
                    },
                  ],
                },
              },
              _ => throw StateError(request.path),
            };
            return (statusCode: 200, body: {'code': 200, 'data': data});
          });
        final root = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: ProviderScope(
              overrides: [
                apiClientProvider.overrideWithValue(ApiClient(dio)),
                deviceRepositoryProvider.overrideWithValue(devices),
                contactRepositoryProvider.overrideWithValue(contacts),
              ],
              child: MaterialApp(
                theme: AppTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.6 : 1),
                  ),
                  child: child!,
                ),
                home: switch (page) {
                  'contacts' => const ContactPage(
                    initialDeviceId: 'TIRZ00000001',
                  ),
                  'records' => const ActivityPage.records(),
                  _ => const ActivityPage.conversations('DEMO'),
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // Supersample so even a one-pixel border on a fractional logical
        // coordinate has fully covered pixels. Inspect the composited image.
        Future<void> check(String name, Finder target, Set<int> colors) async {
          expect(tester.takeException(), isNull);
          final rect = tester.getRect(target);
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(root),
          );
          final hits = await tester.runAsync(() async {
            const scale = 3;
            final image = await boundary.toImage(pixelRatio: scale.toDouble());
            try {
              final data = (await image.toByteData())!;
              final found = <int, int>{};
              for (
                int y = (rect.top * scale).ceil();
                y < (rect.bottom * scale).floor();
                y++
              ) {
                for (
                  int x = (rect.left * scale).ceil();
                  x < (rect.right * scale).floor();
                  x++
                ) {
                  final rgb = data.getUint32((y * image.width + x) * 4) >>> 8;
                  if (colors.contains(rgb)) found[rgb] = (found[rgb] ?? 0) + 1;
                }
              }
              return found;
            } finally {
              image.dispose();
            }
          });
          for (final color in colors) {
            expect(
              hits![color] ?? 0,
              greaterThan(20),
              reason: '$name missing #${color.toRadixString(16)}',
            );
          }
        }

        if (page != 'conversations') {
          await check(page, find.widgetWithText(ChoiceChip, '全部'), {
            0xebf5ef,
            0xb7e1c9,
          });
          final other = page == 'contacts' ? '我的设备' : '声音检测';
          await tester.tap(find.widgetWithText(ChoiceChip, other));
          await tester.pumpAndSettle();
          await check(
            '$page-selected',
            find.widgetWithText(ChoiceChip, other),
            {0xebf5ef, 0xb7e1c9},
          );
        }
        if (page == 'contacts') return;
        Future<void> banner(String name, String text) async {
          final label = find.text(text);
          expect(label, findsOneWidget);
          final card = find
              .ancestor(of: label, matching: find.byType(DecoratedBox))
              .first;
          await check(name, card, {0xeef5fc, 0xcfe2f5, 0x2563eb});
        }

        const conversation = '本页 AI 助手回复内容由人工智能（AI）生成，仅供参考';
        await banner(
          '$page-list',
          page == 'records' ? '以下识别摘要与分析结果由人工智能（AI）生成，仅供参考' : conversation,
        );
        final entry = find.byIcon(Icons.chevron_right).first;
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        await tester.tap(entry);
        await tester.pumpAndSettle();
        await banner(
          '$page-detail',
          page == 'records' ? '内容由 AI 生成，请注意核实。' : conversation,
        );
      });
    }
  }
}
