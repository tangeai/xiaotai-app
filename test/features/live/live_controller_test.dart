import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/rtc/microphone_permission_gateway.dart';
import 'package:thingconnect/core/rtc/rtc_runtime.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/live/hardware_controls.dart';
import 'package:thingconnect/features/live/live_controller.dart';
import 'package:thingconnect/features/live/live_state.dart';

import '../../helpers/fake_rtc_session.dart';
import '../../helpers/mocks.dart';

void main() {
  late MockDeviceRepository repository;
  late _FakeRuntime runtime;
  late _QueueSessionFactory sessionFactory;
  late _FakeMicrophonePermissionGateway permissionGateway;

  setUp(() {
    repository = MockDeviceRepository();
    when(
      () => repository.getRtcToken('TIRZ00000001'),
    ).thenAnswer((_) async => _token());
    runtime = _FakeRuntime();
    sessionFactory = _QueueSessionFactory();
    permissionGateway = _FakeMicrophonePermissionGateway();
  });

  LiveController createController() {
    return LiveController(
      deviceId: 'TIRZ00000001',
      deviceRepository: repository,
      runtime: runtime,
      sessionFactory: sessionFactory,
      microphonePermissionGateway: permissionGateway,
      connectionTimeout: const Duration(seconds: 30),
      retryDelay: Duration.zero,
    );
  }

  for (final path in ['failed', 'onError', 'failed+onError']) {
    test('TC-APP-TALK-005 $path before running', () async {
      final s = SubmittedInput();
      sessionFactory.sessions.add(s);
      final c = createController();
      await c.connect();
      await c.beginTalkback();
      expect(c.talkHeld, isTrue);
      expect(c.state.talking, isFalse);
      if (path.startsWith('failed')) s.fail();
      if (path.endsWith('onError')) s.fail(error: true);
      await Future<void>.delayed(Duration.zero);
      expect(
        (
          c.talkHeld,
          c.state.talking,
          s.calls.where((v) => v == 'stopTalkback').length,
        ),
        (false, false, 1),
      );
      expect(c.state.noticeMessage, contains('输入设备'));
      expect(c.state.noticeMessage, isNot(matches('[a-zA-Z]')));
      await c.endTalkback();
      await c.leavePage();
      expect(s.calls.where((v) => v == 'stopTalkback'), hasLength(1));
      c.dispose();
    });
  }
  for (final timeout in [true, false]) {
    testWidgets('TC-APP-TALK-005 stop locks on timeout=$timeout', (
      tester,
    ) async {
      final s = SubmittedInput()
        ..stopAction = () => timeout
            ? Completer<void>().future
            : Future.error(StateError('failed'));
      sessionFactory.sessions.add(s);
      final c = createController();
      await c.connect();
      await c.beginTalkback();
      s.fail(error: true);
      s.fail();
      await tester.pump();
      expect(c.talkHeld, isFalse);
      await tester.pump(const Duration(seconds: 3));
      expect(c.state.locked, isTrue);
      expect(c.state.errorMessage, contains('退出'));
      await c.beginTalkback();
      expect(s.calls.where((v) => v.endsWith('Talkback')), [
        'startTalkback',
        'stopTalkback',
      ]);
      c.dispose();
    });
  }

  test('REQ-TALK-01 synchronous 6110 clears and allows manual retry', () async {
    final s = SubmittedInput()
      ..startFailure = const RtcException(
        stage: 'talkback_start',
        code: 6110,
        message: 'AudioConverter failed',
      );
    sessionFactory.sessions.add(s);
    final c = createController();
    await c.connect();
    await c.beginTalkback();
    await Future<void>.delayed(Duration.zero);
    expect(c.talkHeld, isFalse);
    expect(c.state.talking, isFalse);
    expect(c.state.noticeMessage, '对讲失败，请检查麦克风权限或输入设备后重试');
    expect(s.calls, ['start', 'startTalkback', 'stopTalkback']);
    s.startFailure = null;
    await c.beginTalkback();
    expect(c.talkHeld, isTrue);
    expect(s.calls.last, 'startTalkback');
    await c.leavePage();
    c.dispose();
  });

  test(
    'TC-APP-TALK-005 isolates output, old attempts and old sessions',
    () async {
      final s = SubmittedInput();
      final next = SubmittedInput();
      sessionFactory.sessions.addAll([s, next]);
      final c = createController();
      await c.connect();
      await c.beginTalkback();
      s.emit(
        s.currentState.copyWith(
          audioPlaying: true,
          errorCode: 6110,
          errorMessage: '播放异常',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(c.talkHeld, isTrue);
      final old = s.owner;
      s.fail();
      await Future<void>.delayed(Duration.zero);
      await c.beginTalkback();
      s.emit(s.currentState.copyWith(talking: true));
      s.fail(attempt: old, error: true);
      await Future<void>.delayed(Duration.zero);
      expect(c.talkHeld, isTrue);
      expect(c.state.talking, isTrue);
      expect(s.calls.where((v) => v == 'stopTalkback'), hasLength(1));
      final previous = s.owner;
      await c.pause();
      await c.resume();
      await c.beginTalkback();
      next.fail(attempt: previous, error: true);
      await Future<void>.delayed(Duration.zero);
      expect(c.talkHeld, isTrue);
      expect(next.calls, ['start', 'startTalkback']);
      await c.leavePage();
      c.dispose();
    },
  );

  test(
    'REQ-TALK-01 background release failure remains locked after resume',
    () async {
      final s = SubmittedInput()
        ..stopAction = () async => throw StateError('busy');
      sessionFactory.sessions.add(s);
      final c = createController();
      await c.connect();
      await c.beginTalkback();
      s.emit(s.currentState.copyWith(talking: true));
      await Future<void>.delayed(Duration.zero);
      expect(c.state.talking, isTrue);
      await c.pause();
      await c.resume();
      await c.beginTalkback();
      expect(c.talkHeld, isFalse);
      expect(c.state.talking, isFalse);
      expect(c.state.locked, isTrue);
      expect(c.state.errorMessage, contains('退出'));
      expect(s.calls, ['start', 'startTalkback', 'stopTalkback', 'dispose']);
      c.dispose();
    },
  );

  test('late failed ping stops its press but never the next press', () async {
    final session = _HardwareSession();
    sessionFactory.sessions.add(session);
    final c = createController();
    await c.connect();
    final key = c.hardware.single;
    void fail(int i) => session.startConfig!.onReceipt!(
      utf8.encode(
        jsonEncode({
          'control': key.id,
          'req_id': session.ids[i],
          'ok': false,
          'message': 'hold not active',
        }),
      ),
    );
    bool send(String action) => c.sendControl(key, action);
    send('hold_start');
    send('hold_ping');
    send('hold_ping');
    fail(1);
    expect(c.feedback, '操作已自动停止，请松手后重按');
    expect(send('hold_ping'), isFalse);
    expect(send('hold_start'), isTrue);
    fail(0);
    fail(2);
    expect(send('hold_ping'), isTrue);
    fail(3);
    expect(send('hold_stop'), isFalse);
    expect(session.actions, isNot(contains('hold_stop')));
    await c.leavePage();
    c.dispose();
  });
  test('old up and right receipts cannot stop a new up press', () async {
    final session = _HardwareSession();
    sessionFactory.sessions.add(session);
    final c = createController();
    await c.connect();
    final keys = HardwareKey.parse({
      'dpad': {
        'field': 'drive',
        'mode': 'hold',
        'visible': true,
        'values': {'up': 'up', 'right': 'right', 'stop': 'stop'},
      },
    });
    c.hardware = keys;
    final up = keys.first, right = keys.last;
    c.sendControl(up, 'hold_start');
    c.sendControl(up, 'hold_ping');
    c.sendControl(right, 'hold_start');
    c.sendControl(up, 'hold_start');
    for (final i in [2, 0, 1]) {
      session.startConfig!.onReceipt!(
        utf8.encode(
          jsonEncode({
            'control': i == 2 ? right.id : up.id,
            'req_id': session.ids[i],
            'ok': false,
            'message': 'hold not active',
          }),
        ),
      );
    }
    expect(c.feedback, isNull);
    expect(c.sendControl(up, 'hold_ping'), isTrue);
    expect(c.sendControl(up, 'hold_stop'), isTrue);
    session.startConfig!.onReceipt!(
      utf8.encode(
        jsonEncode({
          'control': up.id,
          'req_id': session.ids.last,
          'ok': false,
          'code': 4001,
        }),
      ),
    );
    expect(c.feedback, isNull);
    expect(session.actions.where((s) => s == 'hold_stop'), hasLength(1));
    await c.leavePage();
    c.dispose();
  });
  test('backpressure bounds pending pings and stops once', () async {
    final session = _HardwareSession();
    sessionFactory.sessions.add(session);
    final c = createController();
    await c.connect();
    final key = c.hardware.single;
    c.sendControl(key, 'hold_start');
    for (var i = 0; i < 10; i++) {
      c.sendControl(key, 'hold_ping');
    }
    expect(session.actions.where((a) => a == 'hold_stop'), hasLength(1));
    expect(session.actions.last, 'hold_stop');
    await c.leavePage();
    c.dispose();
  });
  test('stop failure latches the microphone lock', () async {
    final session = _FailedStop();
    sessionFactory.sessions.add(session);
    final c = createController();
    await c.connect();
    await c.beginTalkback();
    await c.endTalkback();
    expect(c.state.locked, isTrue);
    await c.beginTalkback();
    expect(session.calls.where((a) => a == 'startTalkback'), hasLength(1));
    await c.leavePage();
    c.dispose();
  });
  test('403 cannot be retried', () async {
    when(() => repository.getRtcToken(any())).thenThrow(
      const AppFailure(
        kind: FailureKind.forbidden,
        message: '无权',
        httpStatus: 403,
      ),
    );
    final c = createController();
    await c.connect();
    await c.retry();
    expect(c.state.blocked, isTrue);
    expect(c.state.autoRetryCount, 0);
    verify(() => repository.getRtcToken(any())).called(1);
    c.dispose();
  });
  test(
    'only the latest receipt for this control and live session is applied',
    () async {
      final session = _HardwareSession();
      sessionFactory.sessions.add(session);
      final controller = createController();
      await controller.connect();
      final key = controller.hardware.single;
      final receive = session.startConfig!.onReceipt!;
      controller.sendControl(key, 'click');
      controller.sendControl(key, 'click');
      void reply(int index) => receive(
        utf8.encode(
          jsonEncode({
            'control': key.id,
            'req_id': session.ids[index],
            'active': true,
            'ok': false,
            'message': '设备忙',
          }),
        ),
      );
      receive([255]);
      reply(0);
      expect(controller.feedback, isNull);
      reply(1);
      expect(controller.feedback, '设备忙');
      expect(controller.warning, isTrue);
      expect(controller.activeControls[key.id], isTrue);
      controller.sendControl(key, 'click');
      await controller.pause();
      reply(2);
      expect(controller.feedback, isNull);
      expect(controller.activeControls, isEmpty);
      controller.dispose();
    },
  );
  for (final reason in ['pause', 'talk', 'leave']) {
    test(
      'stops active hardware before $reason and rejects stale pings',
      () async {
        final session = _HardwareSession();
        sessionFactory.sessions.add(session);
        final controller = createController();
        await controller.connect();
        final key = controller.hardware.single;
        expect(controller.sendControl(key, 'hold_start'), isTrue);
        switch (reason) {
          case 'pause':
            await controller.pause();
          case 'talk':
            await controller.beginTalkback();
          case 'leave':
            await controller.leavePage();
        }
        expect(controller.sendControl(key, 'hold_ping'), isFalse);
        expect(session.actions, ['hold_start', 'hold_stop']);
        await controller.leavePage();
        controller.dispose();
      },
    );
  }
  test('uses the SDK default endpoint and reflects media states', () async {
    final session = FakeRtcSession();
    sessionFactory.sessions.add(session);
    final controller = createController();

    await controller.connect();

    expect(controller.state.phase, LivePhase.connected);
    expect(runtime.calls, <String>['app-1']);
    expect(session.startConfig?.remoteId, 'TIRZ00000001');
    expect(session.startConfig?.token, 'short-lived-token');
    expect(controller.state.streamProfile?.cameraRotation, 90);
    expect(
      controller.state.streamProfile?.aspectRatio,
      closeTo(16 / 9, 0.0001),
    );
    session.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        audioPlaying: true,
        videoRendering: true,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.audioPlaying, isTrue);
    expect(controller.state.videoRendering, isTrue);
    expect(controller.state.statusLabel, '画面与声音已就绪');

    await controller.leavePage();
    controller.dispose();
  });

  test(
    'automatically retries three times, then supports manual retry',
    () async {
      final first = FakeRtcSession(autoConnect: false);
      final second = FakeRtcSession(autoConnect: false);
      final third = FakeRtcSession();
      sessionFactory.sessions.addAll(<FakeRtcSession>[
        first,
        second,
        FakeRtcSession(autoConnect: false),
        FakeRtcSession(autoConnect: false),
        third,
      ]);
      final controller = createController();

      await controller.connect();
      first.emit(
        const RtcSessionState(
          phase: RtcSessionPhase.failed,
          errorCode: 7001,
          errorMessage: '第一次失败',
        ),
      );
      await _flushTimers();

      expect(sessionFactory.createdCount, 2);
      expect(controller.state.autoRetryCount, 1);
      expect(first.calls, contains('dispose'));
      second.emit(
        const RtcSessionState(
          phase: RtcSessionPhase.failed,
          errorCode: 7002,
          errorMessage: '第二次失败',
        ),
      );
      await _flushTimers();

      expect(sessionFactory.createdCount, 3);
      expect(second.calls, contains('dispose'));
      for (var i = 0; i < 2; i++) {
        sessionFactory.sessions[sessionFactory.createdCount - 1].emit(
          const RtcSessionState(phase: RtcSessionPhase.failed, errorCode: 7002),
        );
        await _flushTimers();
      }
      expect(controller.state.phase, LivePhase.failed);
      expect(sessionFactory.createdCount, 4);
      await controller.retry();
      expect(sessionFactory.createdCount, 5);
      expect(controller.state.phase, LivePhase.connected);
      await controller.leavePage();
      controller.dispose();
    },
  );

  test('pause releases the session and ignores its late callbacks', () async {
    final session = FakeRtcSession(closeOnDispose: false);
    sessionFactory.sessions.add(session);
    final controller = createController();
    await controller.connect();

    await controller.pause();

    expect(controller.state.phase, LivePhase.paused);
    expect(
      session.calls,
      containsAllInOrder(<String>['start', 'stopTalkback', 'dispose']),
    );
    session.emit(
      const RtcSessionState(
        phase: RtcSessionPhase.connected,
        videoRendering: true,
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.phase, LivePhase.paused);
    expect(controller.state.videoRendering, isFalse);

    await session.close();
    await controller.leavePage();
    controller.dispose();
  });

  test('resume reconnects once after repeated background events', () async {
    final first = FakeRtcSession(closeOnDispose: false);
    final second = FakeRtcSession();
    sessionFactory.sessions.addAll(<FakeRtcSession>[first, second]);
    final controller = createController();
    await controller.connect();

    await Future.wait<void>(<Future<void>>[
      controller.pause(),
      controller.pause(),
    ]);

    expect(controller.state.phase, LivePhase.paused);
    expect(first.calls.where((call) => call == 'dispose'), hasLength(1));

    await Future.wait<void>(<Future<void>>[
      controller.resume(),
      controller.resume(),
    ]);

    expect(sessionFactory.createdCount, 2);
    expect(controller.state.phase, LivePhase.connected);
    expect(second.calls.where((call) => call == 'start'), hasLength(1));

    await first.close();
    await controller.leavePage();
    controller.dispose();
  });

  test(
    'permission denial is explicit and permanent denial opens settings',
    () async {
      final session = FakeRtcSession();
      sessionFactory.sessions.add(session);
      final controller = createController();
      await controller.connect();

      permissionGateway.result = MicrophonePermissionResult.denied;
      await controller.beginTalkback();
      expect(controller.state.microphoneIssue, LiveMicrophoneIssue.denied);
      expect(session.calls, isNot(contains('startTalkback')));

      permissionGateway.result = MicrophonePermissionResult.permanentlyDenied;
      await controller.beginTalkback();
      expect(
        controller.state.microphoneIssue,
        LiveMicrophoneIssue.permanentlyDenied,
      );
      expect(await controller.openMicrophoneSettings(), isTrue);
      expect(permissionGateway.openSettingsCalls, 1);

      await controller.leavePage();
      controller.dispose();
    },
  );

  test(
    'releasing the gesture while permission is pending never starts input',
    () async {
      final session = FakeRtcSession();
      sessionFactory.sessions.add(session);
      final permission = Completer<MicrophonePermissionResult>();
      permissionGateway.pendingResult = permission.future;
      final controller = createController();
      await controller.connect();

      final begin = controller.beginTalkback();
      await controller.endTalkback();
      permission.complete(MicrophonePermissionResult.granted);
      await begin;

      expect(session.calls, isNot(contains('startTalkback')));
      await controller.leavePage();
      controller.dispose();
    },
  );
  test(
    'repress uses one pending permission and only starts the latest hold',
    () async {
      final session = FakeRtcSession();
      sessionFactory.sessions.add(session);
      final permission = Completer<MicrophonePermissionResult>();
      permissionGateway.pendingResult = permission.future;
      final controller = createController();
      await controller.connect();
      final first = controller.beginTalkback();
      await controller.endTalkback();
      final second = controller.beginTalkback();
      permission.complete(MicrophonePermissionResult.granted);
      await Future.wait([first, second]);
      expect(permissionGateway.requests, 1);
      expect(session.calls.where((c) => c == 'startTalkback'), hasLength(1));
      expect(controller.state.talking, isTrue);
      await controller.endTalkback();
      session.emit(session.currentState.copyWith(talking: true));
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.talking, isFalse);
      await controller.leavePage();
      controller.dispose();
    },
  );

  for (final action in [
    'pause',
    'leave',
    'disconnect',
    'connecting',
    'dispose',
  ]) {
    test('late permission cannot start after $action', () async {
      final session = FakeRtcSession();
      sessionFactory.sessions.add(session);
      final permission = Completer<MicrophonePermissionResult>();
      permissionGateway.pendingResult = permission.future;
      final controller = createController();
      await controller.connect();
      final pending = controller.beginTalkback();
      switch (action) {
        case 'pause':
          await controller.pause();
        case 'leave':
          await controller.leavePage();
        case 'disconnect':
          session.emit(const RtcSessionState(phase: RtcSessionPhase.failed));
        case 'connecting':
          session.emit(
            const RtcSessionState(phase: RtcSessionPhase.connecting),
          );
          session.emit(const RtcSessionState(phase: RtcSessionPhase.connected));
        case 'dispose':
          controller.dispose();
      }
      await Future<void>.value();
      permission.complete(MicrophonePermissionResult.granted);
      await pending;
      expect(session.calls, isNot(contains('startTalkback')));
      if (action != 'dispose') {
        await controller.leavePage();
        controller.dispose();
      }
    });
  }

  test('a rapid repress waits until the previous stop completes', () async {
    final session = _DelayedStopSession();
    sessionFactory.sessions.add(session);
    final controller = createController();
    await controller.connect();
    await controller.beginTalkback();
    final stop = controller.endTalkback();
    final next = controller.beginTalkback();
    await Future<void>.delayed(Duration.zero);
    expect(session.calls.where((c) => c == 'startTalkback'), hasLength(1));
    session.release.complete();
    await Future.wait([stop, next]);
    expect(session.calls, [
      'start',
      'startTalkback',
      'stopTalkback',
      'startTalkback',
    ]);
    await controller.leavePage();
    controller.dispose();
  });
  for (final action in ['release', 'pause', 'leave', 'disconnect']) {
    test('cancel during input setup prevents capture on $action', () async {
      final session = _DelayedSetupSession();
      sessionFactory.sessions.add(session);
      final controller = createController();
      await controller.connect();
      final start = controller.beginTalkback();
      await session.configuring.future;
      final Future<void> cancel;
      switch (action) {
        case 'release':
          cancel = controller.endTalkback();
        case 'pause':
          cancel = controller.pause();
        case 'leave':
          cancel = controller.leavePage();
        default:
          session.emit(const RtcSessionState(phase: RtcSessionPhase.failed));
          cancel = Future<void>.value();
      }
      session.ready.complete();
      await Future.wait([start, cancel]);
      expect(session.calls, isNot(contains('startTalkback')));
      await controller.leavePage();
      expect(session.calls, containsAllInOrder(['stopTalkback', 'dispose']));
      controller.dispose();
    });
  }
  test(
    'release during native start stops before the next press can publish',
    () async {
      final session = _StartingSession();
      sessionFactory.sessions.add(session);
      final controller = createController();
      await controller.connect();
      final first = controller.beginTalkback();
      await session.submitted.future;
      final stop = controller.endTalkback();
      expect(controller.state.talking, isFalse);
      final second = controller.beginTalkback();
      session.started.complete();
      await Future.wait([first, stop, second]);
      await Future<void>.delayed(Duration.zero);
      expect(session.calls, [
        'start',
        'startTalkback',
        'stopTalkback',
        'startTalkback',
      ]);
      expect(controller.state.talking, isTrue);
      await controller.pause();
      expect(controller.state.talking, isFalse);
      expect(session.calls.sublist(4), ['stopTalkback', 'dispose']);
      controller.dispose();
    },
  );
}

RtcToken _token() {
  return const RtcToken(
    controls: {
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
    },
    token: 'short-lived-token',
    appId: 'app-1',
    endpoint: 'https://rtc.example.com',
    inCall: false,
    streamProfile: StreamProfile(
      cameraRotation: 90,
      aspectRatio: 16 / 9,
      horizontalMirror: true,
      verticalMirror: false,
      objectFit: 'contain',
    ),
  );
}

Future<void> _flushTimers() async {
  await Future<void>.delayed(const Duration(milliseconds: 10));
}

class _FakeRuntime implements RtcRuntime {
  final calls = <String>[];

  @override
  Future<void> ensureInitialized({required String appId}) async {
    calls.add(appId);
  }

  @override
  Future<RtcLogExportResult> exportAppLogs() async {
    return (saved: true, path: '/tmp/thingconnect-tirtc.log');
  }

  @override
  Future<RtcLogUploadResult> uploadLogs() async => (code: 0, logId: 'log-1');
}

class _QueueSessionFactory implements RtcSessionFactory {
  final sessions = <FakeRtcSession>[];
  var createdCount = 0;

  @override
  RtcSession create() {
    final session = sessions[createdCount];
    createdCount += 1;
    return session;
  }
}

class _FakeMicrophonePermissionGateway implements MicrophonePermissionGateway {
  MicrophonePermissionResult result = MicrophonePermissionResult.granted;
  Future<MicrophonePermissionResult>? pendingResult;
  var requests = 0;
  var openSettingsCalls = 0;

  @override
  Future<bool> openSettings() async {
    openSettingsCalls += 1;
    return true;
  }

  @override
  Future<MicrophonePermissionResult> request() async {
    requests++;
    return pendingResult ?? result;
  }
}

class _HardwareSession extends FakeRtcSession implements HardwareChannel {
  final actions = <String>[];
  final ids = <String>[];
  @override
  bool sendHardware(Map<String, Object> command) {
    ids.add(command['req_id']! as String);
    actions.add(command['action']! as String);
    return true;
  }
}

class _DelayedStopSession extends FakeRtcSession {
  final release = Completer<void>();
  @override
  Future<void> stopTalkback() async {
    await release.future;
    await super.stopTalkback();
  }
}

class _DelayedSetupSession extends FakeRtcSession {
  final configuring = Completer<void>();
  final ready = Completer<void>();

  @override
  Future<void> startTalkback({required bool Function() stillHeld}) async {
    configuring.complete();
    await ready.future;
    await super.startTalkback(stillHeld: stillHeld);
  }
}

class _StartingSession extends FakeRtcSession {
  final submitted = Completer<void>();
  final started = Completer<void>();

  @override
  Future<void> startTalkback({required bool Function() stillHeld}) async {
    if (!stillHeld()) return;
    calls.add('startTalkback');
    if (!submitted.isCompleted) submitted.complete();
    await started.future;
    emit(currentState.copyWith(talking: true));
  }
}

class _FailedStop extends FakeRtcSession {
  @override
  Future<void> stopTalkback() async {
    throw StateError('busy');
  }
}
