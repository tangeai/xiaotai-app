import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/features/devices/device_controllers.dart';
import 'package:thingconnect/features/devices/device_list_page.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/devices/device_services.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  const ownedPath = '/v1/user/device/list';
  const owned = {'device_id': 'MY', 'status': 1};
  const shared = {
    'device_id': 'SHARED',
    'device_name': '测试分享设备',
    'share_id': '123',
    'status': 1,
    'online': true,
    'watch_lease_v1': true,
  };
  late ApiDeviceRepository repo;
  late Dio dio;
  late Map<String, List<Object?>> rows;
  final failed = <String>{};
  final reads = <String>[];

  setUp(() {
    reads.clear();
    failed.clear();
    rows = {
      ownedPath: [],
      sharesPath: [shared],
    };
    dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'))
      ..httpClientAdapter = StubHttpClientAdapter((request) {
        final path = request.path;
        reads.add(path);
        final code = failed.contains(path) ? 503 : 200;
        return (
          statusCode: code,
          body: {'code': code, 'data': rows[path] ?? <String, Object?>{}},
        );
      });
    repo = ApiDeviceRepository(ApiClient(dio));
  });

  DeviceListController start() {
    final controller = DeviceListController(repo, null, null, repo.services);
    addTearDown(controller.dispose);
    return controller;
  }

  test(
    'shared cards load before a slow owned request and survive its failure',
    () async {
      final gate = Completer<void>();
      failed.add(ownedPath);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, next) async {
            if (request.path == ownedPath) await gate.future;
            next.next(request);
          },
        ),
      );
      final c = start();
      await pumpEventQueue();
      expect(c.state.devices!.single.shareId, '123');
      expect(c.state.isLoading, isTrue);
      gate.complete();
      await pumpEventQueue();
      expect(c.state.refreshErrorMessage, contains('自有设备'));
      expect(c.state.devices!.single.shared, isTrue);
      expect(await c.resetDevice(c.state.devices!.single), isFalse);
      expect(reads, isNot(contains('/v1/user/device/reset')));
      expect((await repo.includingReceived('SHARED')).single.shared, isTrue);
      failed.clear();
      reads.clear();
      rows[ownedPath] = [owned];
      expect(await c.retryFailed(), isTrue);
      expect(reads, isNot(contains(sharesPath)));
      expect(c.state.devices!.map((d) => d.deviceId), ['MY', 'SHARED']);
    },
  );

  test(
    'leaving during a slow owned request does not restore the share',
    () async {
      final gate = Completer<void>();
      rows[ownedPath] = [owned];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, next) async {
            if (request.path == ownedPath) await gate.future;
            next.next(request);
          },
        ),
      );
      final c = start();
      await pumpEventQueue();
      expect(c.state.devices!.single.shared, isTrue);
      await c.afterLeavingShare('123');
      expect(c.state.devices, isEmpty);
      gate.complete();
      await pumpEventQueue();
      expect(c.state.devices!.single.deviceId, 'MY');
    },
  );

  test(
    'rejects invalid rows independently and drops revoked shares on retry',
    () async {
      rows[ownedPath] = [
        null,
        owned,
        {'device_id': 'SHARED', 'status': 0},
      ];
      rows[sharesPath] = [
        null,
        {'device_id': 'no-grant'},
        shared,
        shared,
      ];
      final c = start();
      await pumpEventQueue();
      expect(c.state.devices!.map((d) => d.deviceId), ['MY', 'SHARED']);
      expect(c.state.devices!.last.shared, isTrue);
      expect(c.state.refreshErrorMessage, contains('部分分享设备'));
      reads.clear();
      failed.add(sharesPath);
      final refresh = c.retryFailed();
      expect(c.state.devices!.single.deviceId, 'MY');
      expect(await refresh, isFalse);
      expect(reads, isNot(contains(ownedPath)));
      expect(c.state.devices!.single.deviceId, 'MY');
      failed.clear();
      rows[sharesPath] = [];
      expect(await c.retryFailed(), isTrue);
      expect(c.state.devices!.single.deviceId, 'MY');
      expect(c.state.refreshErrorMessage, isNull);
    },
  );

  testWidgets(
    'empty owned list accepts a shared device and offers retry on failure',
    (tester) async {
      final c = DeviceListController(repo, null, null, repo.services);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [deviceListControllerProvider.overrideWith((_) => c)],
          child: const MaterialApp(home: DeviceListPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('测试分享设备'), findsOneWidget);
      expect(find.text('分享'), findsOneWidget);
      await tester.tap(find.byTooltip('更多设备操作'));
      await tester.pumpAndSettle();
      expect(find.text('退出分享'), findsOneWidget);
      for (final action in ['解绑设备', '分享设备', '管理分享']) {
        expect(find.text(action), findsNothing);
      }
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      failed.add(sharesPath);
      unawaited(c.load());
      await tester.pumpAndSettle();
      expect(find.text('测试分享设备'), findsNothing);
      expect(find.textContaining('添加第一台设备'), findsNothing);
      expect(find.textContaining('分享设备加载失败'), findsOneWidget);
      failed.clear();
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('测试分享设备'), findsOneWidget);
      rows[sharesPath] = [];
      unawaited(c.load());
      await tester.pumpAndSettle();
      expect(find.textContaining('添加第一台设备'), findsOneWidget);
      expect(find.text('测试分享设备'), findsNothing);
    },
  );
}
