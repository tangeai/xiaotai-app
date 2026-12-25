import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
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
  testWidgets('keeps the video stage size stable from waiting to rendering', (
    tester,
  ) async {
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
    expect(find.text('WAITING'), findsOneWidget);
    expect(find.text('正在获取连接凭证'), findsWidgets);
    final waitingSize = tester.getSize(find.byKey(stageFinder));
    expect(waitingSize.aspectRatio, closeTo(3 / 4, 0.0001));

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

    expect(find.text('LIVE'), findsOneWidget);
    expect(tester.getSize(find.byKey(stageFinder)), waitingSize);
  });

  testWidgets('renders live media state and drives mute and hold-to-talk', (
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
    final videoSurface = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(videoSurface.aspectRatio, closeTo(3 / 4, 0.0001));
    expect(find.text('设备未声明摄像头能力'), findsNothing);

    session.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        audioPlaying: true,
        videoRendering: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('画面与声音已就绪'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);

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
    await tester.tap(find.byTooltip('静音'));
    await tester.pump();
    expect(session.calls, contains('setMuted:true'));

    final grant = Completer<MicrophonePermissionResult>();
    permission.pending = grant.future;
    final button = find.byKey(const Key('live-talkback-control'));
    final pending = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    expect(find.text('准备中'), findsOneWidget);
    expect(find.text('说话中'), findsNothing);
    await pending.cancel();
    await tester.pump();
    expect(find.text('按住说话'), findsOneWidget);
    grant.complete(MicrophonePermissionResult.granted);
    await tester.pump();
    expect(session.calls, isNot(contains('startTalkback')));
    session.calls.clear();

    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    expect(session.calls, contains('startTalkback'));
    await gesture.up();
    await tester.pump();
    expect(session.calls, contains('stopTalkback'));

    final cancel = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await cancel.cancel();
    await tester.pump();
    expect(session.calls.where((call) => call == 'stopTalkback'), hasLength(2));
    final slide = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    expect(find.text('说话中'), findsOneWidget);
    await slide.moveBy(const Offset(-49, 0));
    await tester.pump();
    expect(session.calls.where((call) => call == 'stopTalkback'), hasLength(2));
    expect(find.text('说话中'), findsOneWidget);
    await slide.moveBy(const Offset(-111, 0));
    await tester.pump();
    expect(session.calls.where((call) => call == 'stopTalkback'), hasLength(3));
    expect(find.text('按住说话'), findsOneWidget);
    await slide.moveBy(const Offset(160, 0));
    await tester.pump();
    expect(
      session.calls.where((call) => call == 'startTalkback'),
      hasLength(3),
    );
    await slide.up();
    await tester.pump();
    expect(session.calls.where((call) => call == 'stopTalkback'), hasLength(3));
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

    expect(find.text('按住说话'), findsOneWidget);
    expect(find.byTooltip('静音'), findsOneWidget);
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
