import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/rtc/microphone_permission_gateway.dart';
import 'package:thingconnect/core/rtc/rtc_runtime.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/core/rtc/tirtc_session.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/live/live_page.dart';

import '../../helpers/device_fixtures.dart';
import '../../helpers/fake_rtc_session.dart';
import '../../helpers/mocks.dart';

void main() {
  for (final width in [320, 390]) {
    for (final busy in [true, false]) {
      testWidgets('painted ${busy ? "busy toast" : "talk badges"} at $width', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(
          width.toDouble(),
          width == 320 ? 568 : 844,
        );
        addTearDown(tester.view.reset);
        final repository = MockDeviceRepository();
        when(() => repository.getRtcToken('fixture')).thenAnswer(
          (_) async => RtcToken(
            token: 'fixture',
            appId: 'app',
            endpoint: null,
            inCall: busy,
            streamProfile: null,
          ),
        );
        final session = FakeRtcSession();
        final root = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: ProviderScope(
              overrides: [
                deviceRepositoryProvider.overrideWithValue(repository),
                rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
                microphonePermissionGatewayProvider.overrideWithValue(
                  _GrantedPermissionGateway(),
                ),
                rtcSessionFactoryProvider.overrideWithValue(
                  _SingleSessionFactory(session),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(width == 320 ? 1.6 : 1),
                  ),
                  child: child!,
                ),
                home: LivePage(
                  deviceId: 'fixture',
                  device: DeviceSummary.fromJson({
                    'device_id': 'fixture',
                    'device_name': 'WWWWWWWWWWWWW',
                    'status': 1,
                  }),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pumpAndSettle();
        final stage = find.byKey(const Key('live-video-stage'));
        final rect = tester.getRect(stage);
        final control = find.byKey(const Key('live-talkback-control'));
        final stop = find.text('对讲中 · 停止');
        if (!busy) {
          session.emit(
            const RtcSessionState(
              phase: RtcSessionPhase.connected,
              videoRendering: true,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(control);
          await tester.pumpAndSettle();
          await tester.tap(find.text('确认'));
          await tester.pumpAndSettle();
        }
        // Sample actual painted pixels. Chip and TextButton can have identical
        // layout boxes but different transparent tap-target padding.
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(root),
        );
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            return await image.toByteData();
          } finally {
            image.dispose();
          }
        });
        int rgb(int x, int y) => bytes!.getUint32((y * width + x) * 4) >>> 8;
        if (busy) {
          final message = find.text('设备正在其他通话中');
          final label = tester.getRect(message);
          expect(
            rgb(label.left.floor() - 3, label.center.dy.floor()),
            AppColors.surface.toARGB32() & 0xffffff,
          );
          expect(tester.widget<Text>(message).style!.color, AppColors.ink);
          expect(tester.widget<Text>(message).maxLines, 2);
          expect(label.bottom, lessThan(rect.bottom));
          final before = tester.getRect(control);
          await tester.pump(const Duration(seconds: 3));
          expect(message, findsNothing);
          expect(tester.getRect(stage), rect);
          expect(tester.getRect(control), before);
        } else {
          final left = tester.getRect(find.text('实时'));
          final right = tester.getRect(stop);
          expect(left.right, lessThan(right.left));
          final stageColor = AppColors.stage.toARGB32() & 0xffffff;
          List<int> rows(Rect label) => [
            for (int y = rect.top.ceil(); y < rect.top + 64; y++)
              if (rgb(label.center.dx.floor(), y) != stageColor) y,
          ];
          final statusRows = rows(left), stopRows = rows(right);
          expect(statusRows.length, 44);
          expect(stopRows, statusRows);
          expect(
            tester.getSize(find.widgetWithText(TextButton, '对讲中 · 停止')).height,
            greaterThanOrEqualTo(44),
          );
          await tester.tap(find.byTooltip('全屏'));
          tester.view.physicalSize = Size(
            width == 320 ? 568 : 844,
            width.toDouble(),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getRect(find.text('WWWWWWWWWWWWW')).right,
            lessThan(tester.getRect(stop).left),
          );
          await tester.tap(stop);
          await tester.pumpAndSettle();
          expect(session.calls.last, 'stopTalkback');
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final screen in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
    const Size(568, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('diagnostics and long labels at $screen', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = screen;
      addTearDown(tester.view.reset);
      final repository = MockDeviceRepository();
      when(() => repository.getRtcToken('fixture')).thenAnswer(
        (_) async => RtcToken(
          token: 'fixture',
          appId: 'app',
          endpoint: null,
          inCall: false,
          streamProfile: null,
          controlView: const {'can_edit': true},
          controls: {
            'dpad': {
              'visible': true,
              'field': 'motion',
              'mode': 'hold',
              'values': {
                'up': 'north',
                'left': 'west',
                'right': 'east',
                'down': 'south',
                'stop': 'stop',
              },
            },
            'center': {
              'visible': true,
              'field': 'reset',
              'mode': 'hold',
              'label': '复位',
              'value': 'reset',
            },
            'keys': [
              for (var i = 1; i <= 7; i++)
                {
                  'slot': 'k$i',
                  'visible': true,
                  'label': 'WWWWWWWWWWWWW长文本',
                  'field': 'key',
                  'mode': 'hold',
                  'value': 'run',
                },
            ],
          },
        ),
      );
      final session = FakeRtcSession();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceRepositoryProvider.overrideWithValue(repository),
            rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
            microphonePermissionGatewayProvider.overrideWithValue(
              _GrantedPermissionGateway(),
            ),
            rtcSessionFactoryProvider.overrideWithValue(
              _SingleSessionFactory(session),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.6)),
              child: child!,
            ),
            home: LivePage(
              deviceId: 'fixture',
              device: DeviceSummary.fromJson({
                'device_id': 'fixture',
                'device_name': 'WWWWWWWWWWWWW',
                'status': 1,
              }),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      session.emit(
        const RtcSessionState(
          phase: RtcSessionPhase.connected,
          videoRendering: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('连接诊断'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<BottomSheet>(find.byType(BottomSheet)).backgroundColor,
        Colors.white,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('foreground failure freezes the stage and backs off 1/2/4s', (
    tester,
  ) async {
    final repository = MockDeviceRepository();
    var attempts = 0;
    when(() => repository.getRtcToken('fixture')).thenAnswer((_) async {
      if (++attempts > 1) throw TimeoutException('offline');
      return const RtcToken(
        token: 'fixture',
        appId: 'app',
        endpoint: null,
        inCall: false,
        streamProfile: null,
      );
    });
    final session = FakeRtcSession();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceRepositoryProvider.overrideWithValue(repository),
          rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
          rtcSessionFactoryProvider.overrideWithValue(
            _SingleSessionFactory(session),
          ),
        ],
        child: const MaterialApp(home: LivePage(deviceId: 'fixture')),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    session.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        videoRendering: true,
      ),
    );
    await tester.pumpAndSettle();
    session.emit(const RtcSessionState(phase: RtcSessionPhase.failed));
    await tester.pump();
    await tester.pump();
    expect(find.byType(RawImage), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byType(RawImage),
        matching: find.byType(ImageFiltered),
      ),
      findsOneWidget,
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.text('重新连接'), findsOneWidget);
    for (final delay in [1, 2, 4]) {
      final before = attempts;
      await tester.pump(Duration(milliseconds: delay * 1000 - 1));
      expect(attempts, before);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(attempts, before + 1);
    }
    expect(find.byType(RawImage), findsNothing);
    expect(find.text('已断开'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(attempts, 4);
  });
  testWidgets('403 offers only a return action without retry', (tester) async {
    final repository = MockDeviceRepository();
    when(() => repository.getRtcToken('fixture')).thenThrow(
      const AppFailure(
        kind: FailureKind.forbidden,
        message: '无权',
        httpStatus: 403,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          deviceRepositoryProvider.overrideWithValue(repository),
          rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
          rtcSessionFactoryProvider.overrideWithValue(
            _SingleSessionFactory(FakeRtcSession()),
          ),
        ],
        child: const MaterialApp(home: LivePage(deviceId: 'fixture')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('返回设备列表').hitTestable(), findsOneWidget);
    expect(find.text('重新连接'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    verify(() => repository.getRtcToken('fixture')).called(1);
  });

  for (final path in [
    'failed',
    'onError',
    'failed+onError',
    'lock',
    'inactive',
  ]) {
    testWidgets('TC-APP-TALK-005 page $path', (tester) async {
      final repository = MockDeviceRepository();
      when(() => repository.getRtcToken('fixture')).thenAnswer(
        (_) async => const RtcToken(
          token: 'fixture',
          appId: 'app',
          endpoint: null,
          inCall: false,
          streamProfile: null,
        ),
      );
      final session = SubmittedInput();
      final permission = _GrantedPermissionGateway();
      final grant = Completer<MicrophonePermissionResult>();
      if (path == 'inactive') permission.pending = grant.future;
      if (path == 'lock') {
        session.stopAction = () async => throw StateError('busy');
      }
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceRepositoryProvider.overrideWithValue(repository),
            rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
            microphonePermissionGatewayProvider.overrideWithValue(permission),
            rtcSessionFactoryProvider.overrideWithValue(
              _SingleSessionFactory(session),
            ),
          ],
          child: const MaterialApp(home: LivePage(deviceId: 'fixture')),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('live-talkback-control'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      if (path == 'inactive') {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        grant.complete(MicrophonePermissionResult.granted);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(session.calls, ['start']);
      } else {
        if (path != 'onError') session.fail();
        if (path.endsWith('onError')) session.fail(error: true);
        await tester.pumpAndSettle();
        expect(find.textContaining('Invalid'), findsNothing);
        if (path == 'lock') {
          expect(find.textContaining('麦克风释放异常'), findsOneWidget);
          expect(find.text('退出'), findsOneWidget);
          return;
        }
        expect(find.text('对讲失败，请检查麦克风权限或输入设备后重试'), findsOneWidget);
        expect(session.calls, ['start', 'startTalkback', 'stopTalkback']);
      }
      expect(find.text('开启对讲'), findsOneWidget);
      expect(find.text('对讲中 · 停止'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(
        session.calls.where((c) => c == 'startTalkback'),
        hasLength(path == 'inactive' ? 0 : 1),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(session.calls.last, 'startTalkback');
      session.emit(session.currentState.copyWith(talking: true));
      await tester.pumpAndSettle();
      expect(find.text('对讲中 · 停止'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(session.calls.last, 'stopTalkback');
    });
  }

  testWidgets(
    'partial microphone start failure stops input until explicit retry',
    (tester) async {
      final repository = MockDeviceRepository();
      when(() => repository.getRtcToken('fixture')).thenAnswer(
        (_) async => const RtcToken(
          token: 'fixture',
          appId: 'app',
          endpoint: null,
          inCall: false,
          streamProfile: null,
        ),
      );
      final session = _FailFirstStart();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceRepositoryProvider.overrideWithValue(repository),
            rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
            microphonePermissionGatewayProvider.overrideWithValue(
              _GrantedPermissionGateway(),
            ),
            rtcSessionFactoryProvider.overrideWithValue(
              _SingleSessionFactory(session),
            ),
          ],
          child: const MaterialApp(home: LivePage(deviceId: 'fixture')),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('live-talkback-control'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(find.text('对讲失败，请检查麦克风权限或输入设备后重试'), findsOneWidget);
      expect(find.text('开启对讲'), findsOneWidget);
      expect(find.text('对讲中 · 停止'), findsNothing);
      expect(session.currentState.talking, isFalse);
      await tester.pump(const Duration(seconds: 10));
      Iterable<String> inputCalls() =>
          session.calls.where((c) => c.endsWith('Talkback'));
      expect(inputCalls(), ['startTalkback', 'stopTalkback']);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('对讲中 · 停止'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(inputCalls(), [
        'startTalkback',
        'stopTalkback',
        'startTalkback',
        'stopTalkback',
      ]);
      expect(find.text('开启对讲'), findsOneWidget);
    },
  );

  testWidgets(
    'L2 cancellation clears, L3 release failure persists above video',
    (tester) async {
      final repository = MockDeviceRepository();
      when(() => repository.getRtcToken('fixture')).thenAnswer(
        (_) async => const RtcToken(
          token: 'fixture',
          appId: 'app',
          endpoint: null,
          inCall: false,
          streamProfile: null,
        ),
      );
      final session = _StopError();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceRepositoryProvider.overrideWithValue(repository),
            rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
            microphonePermissionGatewayProvider.overrideWithValue(
              _GrantedPermissionGateway(),
            ),
            rtcSessionFactoryProvider.overrideWithValue(
              _SingleSessionFactory(session),
            ),
          ],
          child: const MaterialApp(home: LivePage(deviceId: 'fixture')),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('live-talkback-control'));
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('已取消开启对讲'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('已取消开启对讲'), findsNothing);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('对讲已锁'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('退出')).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('live-video-stage'))).dy,
        ),
      );
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('退出'), findsOneWidget);
    },
  );

  testWidgets('adapts the waiting stage to the rotated stream', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final token = Completer<RtcToken>();
    final repository = MockDeviceRepository();
    when(
      () => repository.getRtcToken('TIRZ00000001'),
    ).thenAnswer((_) => token.future);
    final session = FakeRtcSession();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          deviceRepositoryProvider.overrideWithValue(repository),
          rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
          rtcSessionFactoryProvider.overrideWithValue(
            _SingleSessionFactory(session),
          ),
          microphonePermissionGatewayProvider.overrideWithValue(
            _GrantedPermissionGateway(),
          ),
        ],
        child: MaterialApp(
          home: LivePage(
            deviceId: 'TIRZ00000001',
            device: DeviceSummary.fromJson(<String, Object?>{
              'device_id': 'TIRZ00000001',
              'device_name': '客厅学习机',
              'status': 1,
              'online': true,
            }),
          ),
        ),
      ),
    );
    await tester.pump();

    const stageFinder = Key('live-video-stage');
    expect(find.text('等待'), findsOneWidget);
    expect(find.text('正在获取连接凭证'), findsWidgets);
    final waitingSize = tester.getSize(find.byKey(stageFinder));
    expect(waitingSize.aspectRatio, closeTo(16 / 9, 0.0001));

    token.complete(
      const RtcToken(
        token: 'short-lived-token',
        appId: 'app-1',
        endpoint: null,
        inCall: false,
        streamProfile: StreamProfile(
          cameraRotation: 90,
          aspectRatio: 4 / 3,
          horizontalMirror: true,
          verticalMirror: false,
          objectFit: 'cover',
        ),
      ),
    );
    await tester.pumpAndSettle();
    session.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        videoRendering: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('实时'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(stageFinder)).aspectRatio,
      closeTo(3 / 4, .001),
    );
  });

  testWidgets('renders live media state and drives mute and continuous talk', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MockDeviceRepository();
    when(() => repository.getRtcToken('TIRZ00000001')).thenAnswer(
      (_) async => const RtcToken(
        controls: {
          'dpad': {
            'visible': true,
            'field': 'dpad',
            'mode': 'hold',
            'values': {
              'up': 'up',
              'down': 'down',
              'left': 'left',
              'right': 'right',
              'stop': 'stop',
            },
          },
          'keys': [
            {
              'slot': 'k1',
              'visible': true,
              'label': '开关',
              'field': 'led',
              'value': 'on',
              'mode': 'click',
            },
          ],
        },
        controlView: {'can_edit': false},
        token: 'short-lived-token',
        appId: 'app-1',
        endpoint: null,
        inCall: false,
        streamProfile: StreamProfile(
          cameraRotation: 90,
          aspectRatio: 16 / 9,
          horizontalMirror: true,
          verticalMirror: false,
          objectFit: 'cover',
        ),
      ),
    );
    final session = FakeRtcSession();

    final permission = _GrantedPermissionGateway();
    final runtime = _FakeRuntime();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          deviceRepositoryProvider.overrideWithValue(repository),
          rtcRuntimeProvider.overrideWithValue(runtime),
          rtcSessionFactoryProvider.overrideWithValue(
            _SingleSessionFactory(session),
          ),
          microphonePermissionGatewayProvider.overrideWithValue(permission),
        ],
        child: MaterialApp(
          home: LivePage(deviceId: 'TIRZ00000001', device: deviceFixture()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('客厅学习机'), findsOneWidget);
    expect(find.text('TIRZ00000001'), findsNothing);
    expect(find.text('已连接，等待媒体'), findsWidgets);
    expect(
      tester.getSize(find.byKey(const Key('live-video-stage'))).height,
      greaterThan(390),
    );
    expect(find.text('设备未声明摄像头能力'), findsNothing);

    session.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        audioPlaying: true,
        videoRendering: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已连接'), findsOneWidget);
    expect(find.text('实时'), findsOneWidget);

    for (final width in [320.0, 375.0, 430.0]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 640);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('live-talkback-control'))).height,
        greaterThanOrEqualTo(44),
      );
      expect(find.text('关闭声音'), findsOneWidget);
      expect(find.text('开关'), findsOneWidget);
      expect(find.byTooltip('控制设置'), findsNothing);
      expect(tester.takeException(), isNull);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭声音'));
    await tester.pump();
    expect(session.calls, contains('setMuted:true'));

    final grant = Completer<MicrophonePermissionResult>();
    permission.pending = grant.future;
    final button = find.byKey(const Key('live-talkback-control'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(find.text('关闭对讲'), findsOneWidget);
    await tester.tap(button);
    grant.complete(MicrophonePermissionResult.granted);
    await tester.pumpAndSettle();
    expect(session.calls, isNot(contains('startTalkback')));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('对讲中 · 停止'), findsOneWidget);
    await tester.tap(find.text('对讲中 · 停止'));
    await tester.pumpAndSettle();
    expect(session.calls.last, 'stopTalkback');
    await tester.tap(find.byTooltip('全屏'));
    await tester.pumpAndSettle();
    expect(find.text('退出全屏'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('退出全屏'), findsNothing);
    await tester.tap(find.byKey(const Key('live-video-stage')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出全屏'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('连接诊断'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('下载本地日志'));
    await tester.pumpAndSettle();
    expect(runtime.exportCalls, 1);
    expect(find.text('本地日志已保存'), findsOneWidget);

    await tester.tap(find.text('上传 SDK 日志'));
    await tester.pumpAndSettle();
    expect(runtime.uploadCalls, 1);
    expect(find.text('日志上传成功'), findsOneWidget);
    expect(find.textContaining('sdk-log-1'), findsOneWidget);
  });

  testWidgets('fits the live controls on a phone landscape viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final repository = MockDeviceRepository();
    when(() => repository.getRtcToken('TIRZ00000001')).thenAnswer(
      (_) async => const RtcToken(
        controls: {
          'dpad': {
            'visible': true,
            'field': 'dpad',
            'mode': 'hold',
            'values': {
              'up': 'up',
              'down': 'down',
              'left': 'left',
              'right': 'right',
              'stop': 'stop',
            },
          },
          'keys': [
            {
              'slot': 'k1',
              'visible': true,
              'label': '开关',
              'field': 'led',
              'value': 'on',
              'mode': 'click',
            },
          ],
        },
        controlView: {'can_edit': false},
        token: 'short-lived-token',
        appId: 'app-1',
        endpoint: null,
        inCall: false,
        streamProfile: null,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          deviceRepositoryProvider.overrideWithValue(repository),
          rtcRuntimeProvider.overrideWithValue(_FakeRuntime()),
          rtcSessionFactoryProvider.overrideWithValue(
            _SingleSessionFactory(FakeRtcSession()),
          ),
          microphonePermissionGatewayProvider.overrideWithValue(
            _GrantedPermissionGateway(),
          ),
        ],
        child: MaterialApp(
          home: LivePage(deviceId: 'TIRZ00000001', device: deviceFixture()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('开启对讲'), findsOneWidget);
    expect(find.text('关闭声音'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FakeRuntime implements RtcRuntime {
  var uploadCalls = 0;
  var exportCalls = 0;

  @override
  Future<void> ensureInitialized({required String appId}) async {}

  @override
  Future<RtcLogExportResult> exportAppLogs() async {
    exportCalls += 1;
    return (saved: true, path: '/tmp/thingconnect-tirtc.log');
  }

  @override
  Future<RtcLogUploadResult> uploadLogs() async {
    uploadCalls += 1;
    return (code: 0, logId: 'sdk-log-1');
  }
}

class _SingleSessionFactory implements RtcSessionFactory {
  _SingleSessionFactory(this.session);

  final RtcSession session;

  @override
  RtcSession create() => session;
}

class _GrantedPermissionGateway implements MicrophonePermissionGateway {
  Future<MicrophonePermissionResult>? pending;
  @override
  Future<bool> openSettings() async => true;

  @override
  Future<MicrophonePermissionResult> request() async {
    return pending ?? MicrophonePermissionResult.granted;
  }
}

class _FailFirstStart extends FakeRtcSession {
  bool first = true;

  @override
  Future<void> startTalkback({required bool Function() stillHeld}) async {
    await super.startTalkback(stillHeld: stillHeld);
    if (first) {
      first = false;
      throw const RtcException(
        stage: 'talkback_start',
        code: -1,
        message: '对讲启动失败，请稍后重试',
      );
    }
  }
}

class _StopError extends FakeRtcSession {
  @override
  Future<void> stopTalkback() async {
    throw StateError('busy');
  }
}
