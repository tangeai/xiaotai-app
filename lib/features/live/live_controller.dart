import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/rtc/microphone_permission_gateway.dart';
import 'package:thingconnect/core/rtc/rtc_runtime.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/core/rtc/tirtc_session.dart';
import 'package:thingconnect/features/devices/device_repository.dart';
import 'package:thingconnect/features/live/hardware_controls.dart';
import 'package:thingconnect/features/live/live_state.dart';

class LiveController extends StateNotifier<LiveState> {
  LiveController({
    required this.deviceId,
    required DeviceRepository deviceRepository,
    required RtcRuntime runtime,
    required RtcSessionFactory sessionFactory,
    required MicrophonePermissionGateway microphonePermissionGateway,
    this.connectionTimeout = const Duration(seconds: 18),
    this.retryDelay = const Duration(milliseconds: 800),
  }) : _deviceRepository = deviceRepository,
       _runtime = runtime,
       _sessionFactory = sessionFactory,
       _microphonePermissionGateway = microphonePermissionGateway,
       super(const LiveState());

  final String deviceId;
  final DeviceRepository _deviceRepository;
  final RtcRuntime _runtime;
  final RtcSessionFactory _sessionFactory;
  final MicrophonePermissionGateway _microphonePermissionGateway;
  final Duration connectionTimeout;
  final Duration retryDelay;

  final _timeline = <RtcDiagnosticEvent>[];
  Stopwatch _clock = Stopwatch();
  RtcSession? _session;
  List<HardwareKey> hardware = const [];
  bool collapsed = true;
  Map<String, Object?>? controlView;
  final _latest = <String, String>{};
  final activeControls = <String, bool>{};
  String? feedback;
  bool warning = false;
  Timer? _feedbackTimer;
  void _clearControls() {
    _feedbackTimer?.cancel();
    feedback = null;
    _latest.clear();
    activeControls.clear();
    controlView = null;
  }

  void updateControls(int epoch, Map<String, Object?> view) {
    if (!_accept(epoch) ||
        !state.isConnected ||
        controlView?['can_edit'] != true) {
      return;
    }
    _stopControl();
    _clearControls();
    controlView = view;
    final config = view['effective'] as Map;
    hardware = HardwareKey.parse(config);
    collapsed = config['default_collapsed'] == true;
    _setState(state.copyWith());
  }

  void _receipt(int epoch, List<int> bytes) {
    if (!_accept(epoch) || !state.isConnected || bytes.length > 4096) return;
    try {
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map) return;
      final id = data['control'], req = data['req_id'];
      if (id is! String || req is! String || _latest[id] != req) return;
      _latest.remove(id);
      if (data['active'] case final bool active) activeControls[id] = active;
      final message = data['message'], ok = data['ok'];
      if ((message is String && message.isNotEmpty) || ok is bool) {
        warning = ok == false;
        feedback = message is String && message.isNotEmpty
            ? String.fromCharCodes(message.runes.take(160))
            : ok == true
            ? '操作成功'
            : '操作失败';
        _feedbackTimer?.cancel();
        _feedbackTimer = Timer(const Duration(milliseconds: 2500), () {
          if (_accept(epoch)) {
            feedback = null;
            _setState(state.copyWith());
          }
        });
      }
      _setState(state.copyWith());
    } on FormatException {
      return;
    }
  }

  int _seq = 0;
  int get generation => _generation;
  HardwareKey? _heldControl;
  void _stopControl() {
    final key = _heldControl;
    if (key != null) sendControl(key, 'hold_stop');
    _heldControl = null;
  }

  bool sendControl(HardwareKey key, String action) {
    final channel = _session;
    if (channel is! HardwareChannel ||
        !hardware.contains(key) ||
        !state.isConnected ||
        _closed ||
        _leaving ||
        !_foreground) {
      return false;
    }
    if (action != 'hold_stop' && (state.inCall || state.talking || talkHeld)) {
      return false;
    }
    if ((action == 'hold_ping' || action == 'hold_stop') &&
        _heldControl != key) {
      return false;
    }
    if (action == 'hold_start' && _heldControl != null) return false;
    if (action == 'hold_stop') _heldControl = null;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final seq = ++_seq;
    _latest[key.id] = 'ctl-$seq-$ts';
    bool sent;
    try {
      sent = (channel as HardwareChannel).sendHardware({
        'req_id': 'ctl-$seq-$ts',
        'control': key.id,
        'field': key.field,
        'action': action,
        'value': action == 'hold_stop' ? key.stop : key.value,
        'seq': seq,
        'ts': ts,
      });
    } on Object {
      sent = false;
    }
    if (!sent) _latest.remove(key.id);
    if (sent && action == 'hold_start') _heldControl = key;
    return sent;
  }

  StreamSubscription<RtcSessionState>? _sessionSubscription;
  Future<void>? _connectOperation;
  Future<void>? _pauseOperation;
  Future<void>? _releaseOperation;
  Timer? _connectionTimer;
  Timer? _retryTimer;
  var _generation = 0;
  var _handledFailureGeneration = -1;
  var _seenSessionDiagnostics = 0;
  var _autoRetryCount = 0;
  Object? _hold;
  bool get talkHeld => _hold != null;
  bool _inputRequested = false;
  Future<MicrophonePermissionResult>? _permission;
  Future<void> _inputOperations = Future<void>.value();
  var _foreground = true;
  var _leaving = false;
  var _closed = false;

  bool get hasVideoView => _session != null;
  double? get videoAspectRatio => _session?.currentState.videoAspectRatio;

  Widget buildVideoView() {
    return _session?.buildVideoView() ?? const SizedBox.expand();
  }

  Future<void> connect() => _requestConnect(manual: true);

  Future<void> retry() => _requestConnect(manual: true);

  Future<void> _requestConnect({required bool manual}) {
    if (_closed || _leaving || !_foreground) {
      return Future<void>.value();
    }
    final operation = _connectOperation;
    if (operation != null) {
      return operation;
    }
    if (manual) {
      _autoRetryCount = 0;
      _clock = Stopwatch()..start();
      _timeline.clear();
    }
    late final Future<void> future;
    future = _runConnect(manual: manual).whenComplete(() {
      if (identical(_connectOperation, future)) {
        _connectOperation = null;
      }
    });
    _connectOperation = future;
    return future;
  }

  Future<void> _runConnect({required bool manual}) async {
    _cancelTimers();
    final generation = ++_generation;
    _handledFailureGeneration = -1;
    await _releaseCurrent();
    if (!_accept(generation)) {
      return;
    }

    _setState(
      state.copyWith(
        phase: manual ? LivePhase.fetchingToken : LivePhase.reconnecting,
        audioPlaying: false,
        videoRendering: false,
        talking: false,
        streamProfile: null,
        errorMessage: null,
        errorCode: null,
        noticeMessage: null,
        autoRetryCount: _autoRetryCount,
      ),
    );
    _record(manual ? 'token_request' : 'retry_token_request');

    try {
      final token = await _deviceRepository.getRtcToken(deviceId);
      if (!_accept(generation)) {
        return;
      }
      controlView = token.controlView;
      hardware = HardwareKey.parse(token.controls);
      collapsed = token.controls?['default_collapsed'] == true;
      _record('token_received');
      _setState(
        state.copyWith(
          phase: LivePhase.initializing,
          inCall: token.inCall,
          streamProfile: token.streamProfile,
        ),
      );
      _record('initialize_start');
      // Production playback follows the SDK default transport endpoint. The
      // business API endpoint is retained only for response compatibility.
      await _runtime.ensureInitialized(appId: token.appId);
      if (!_accept(generation)) {
        return;
      }
      _record('initialized');

      final session = _sessionFactory.create();
      _session = session;
      _seenSessionDiagnostics = 0;
      _sessionSubscription = session.states.listen(
        (sessionState) => _handleSessionState(
          generation: generation,
          sessionState: sessionState,
        ),
      );
      _setState(state.copyWith(phase: LivePhase.connecting));
      _connectionTimer = Timer(connectionTimeout, () {
        _handleFailure(
          generation: generation,
          error: TimeoutException('连接设备超时'),
          stage: 'connect_timeout',
        );
      });
      await session.start(
        RtcSessionConfig(
          appId: token.appId,
          remoteId: deviceId,
          watchGrant: token.watchGrant,
          onReceipt: (bytes) => _receipt(generation, bytes),
          token: token.token,
        ),
      );
      if (!_accept(generation)) {
        return;
      }
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'RTC connection attempt failed',
        error: error,
        stackTrace: stackTrace,
        data: <String, Object?>{'device_id': deviceId},
      );
      _handleFailure(
        generation: generation,
        error: error,
        stage: error is RtcException ? error.stage : 'connect_attempt',
      );
    }
  }

  Future<void> toggleMuted() async {
    final session = _session;
    if (session == null || !state.isConnected) {
      return;
    }
    final nextMuted = !state.muted;
    try {
      await session.setMuted(muted: nextMuted);
      if (!_closed && identical(session, _session)) {
        _setState(state.copyWith(muted: nextMuted, noticeMessage: null));
      }
    } on Object catch (error) {
      _showControlError(_errorMessage(error));
    }
  }

  Future<void> beginTalkback() async {
    final generation = _generation;
    final session = _session;
    if (!_accept(generation) ||
        !_foreground ||
        talkHeld ||
        session == null ||
        !state.isConnected ||
        session.currentState.phase != RtcSessionPhase.connected) {
      return;
    }
    _stopControl();
    final hold = Object();
    _hold = hold;
    _setState(state.copyWith(talking: false));
    bool current() =>
        identical(_hold, hold) &&
        _accept(generation) &&
        _foreground &&
        identical(session, _session) &&
        state.isConnected &&
        session.currentState.phase == RtcSessionPhase.connected;

    try {
      // A permission prompt may outlive a press. Only its latest holder may start.
      final permission = await (_permission ??= _microphonePermissionGateway
          .request()
          .whenComplete(() => _permission = null));
      if (!current()) return;
      switch (permission) {
        case MicrophonePermissionResult.denied:
          _hold = null;
          _setState(
            state.copyWith(
              microphoneIssue: LiveMicrophoneIssue.denied,
              noticeMessage: '需要麦克风权限才能使用按住说话，请重试授权',
            ),
          );
          return;
        case MicrophonePermissionResult.permanentlyDenied:
          _hold = null;
          _setState(
            state.copyWith(
              microphoneIssue: LiveMicrophoneIssue.permanentlyDenied,
              noticeMessage: '麦克风权限已关闭，请到系统设置中开启',
            ),
          );
          return;
        case MicrophonePermissionResult.granted:
          _setState(
            state.copyWith(
              microphoneIssue: LiveMicrophoneIssue.none,
              noticeMessage: null,
            ),
          );
      }

      await (_inputOperations = _inputOperations.then((_) async {
        if (!current()) return;
        _inputRequested = true;
        try {
          await session.startTalkback(stillHeld: current);
        } on Object catch (error) {
          if (current()) {
            // The host may already have partially started capture.
            unawaited(endTalkback());
            _showControlError(_errorMessage(error));
          }
        }
      }));
    } on Object catch (error) {
      if (current()) {
        _hold = null;
        _showControlError(_errorMessage(error));
      }
    }
  }

  Future<void> endTalkback() {
    _hold = null;
    _inputRequested = false;
    final session = _session;
    if (session == null) return Future<void>.value();
    _setState(state.copyWith(talking: false));
    return _inputOperations = _inputOperations.then((_) async {
      try {
        await session.stopTalkback();
      } on Object catch (error) {
        if (identical(session, _session)) {
          _handleFailure(
            generation: _generation,
            error: error,
            stage: 'talkback_stop',
          );
        }
      }
    });
  }

  Future<bool> openMicrophoneSettings() {
    return _microphonePermissionGateway.openSettings();
  }

  Future<RtcLogUploadResult> uploadLogs() => _runtime.uploadLogs();

  Future<RtcLogExportResult> exportAppLogs() => _runtime.exportAppLogs();

  Future<void> pause() {
    _stopControl();
    _foreground = false;
    if (_closed || _leaving || state.phase == LivePhase.paused) {
      return Future<void>.value();
    }
    final operation = _pauseOperation;
    if (operation != null) {
      return operation;
    }
    late final Future<void> future;
    future = _runPause().whenComplete(() {
      if (identical(_pauseOperation, future)) {
        _pauseOperation = null;
      }
    });
    _pauseOperation = future;
    return future;
  }

  Future<void> _runPause() async {
    final generation = ++_generation;
    _cancelTimers();
    _setState(
      state.copyWith(
        phase: LivePhase.paused,
        audioPlaying: false,
        videoRendering: false,
        talking: false,
      ),
    );
    await _releaseCurrent();
    if (!_accept(generation)) {
      return;
    }
    _record('paused');
  }

  Future<void> resume() async {
    if (_closed || _leaving) {
      return;
    }
    _foreground = true;
    await _pauseOperation;
    await _connectOperation;
    if (_closed || _leaving || !_foreground || state.isConnected) {
      return;
    }
    await _requestConnect(manual: false);
  }

  Future<void> leavePage() async {
    if (_leaving || _closed) {
      return;
    }
    _stopControl();
    _leaving = true;
    _foreground = false;
    ++_generation;
    _cancelTimers();
    await _releaseCurrent();
  }

  void _handleSessionState({
    required int generation,
    required RtcSessionState sessionState,
  }) {
    if (!_accept(generation)) {
      return;
    }
    _mergeSessionDiagnostics(sessionState);
    if (sessionState.phase == RtcSessionPhase.failed) {
      _handleFailure(
        generation: generation,
        error: RtcException(
          stage: 'session',
          code: sessionState.errorCode,
          message: sessionState.errorMessage ?? '实时会话失败',
        ),
        stage: 'session_failed',
      );
      return;
    }
    if (talkHeld &&
        (sessionState.phase != RtcSessionPhase.connected ||
            (state.talking && !sessionState.talking))) {
      unawaited(endTalkback());
    }
    if (sessionState.phase == RtcSessionPhase.connected) {
      _connectionTimer?.cancel();
      _connectionTimer = null;
    }
    final nextPhase = switch (sessionState.phase) {
      RtcSessionPhase.connecting => LivePhase.connecting,
      RtcSessionPhase.connected => LivePhase.connected,
      _ => state.phase,
    };
    _setState(
      state.copyWith(
        phase: nextPhase,
        audioPlaying: sessionState.audioPlaying,
        videoRendering: sessionState.videoRendering,
        muted: sessionState.muted,
        talking: _inputRequested && talkHeld && sessionState.talking,
        errorMessage: nextPhase == LivePhase.connected
            ? null
            : state.errorMessage,
        errorCode: nextPhase == LivePhase.connected ? null : state.errorCode,
        noticeMessage: sessionState.errorMessage,
      ),
    );
  }

  void _handleFailure({
    required int generation,
    required Object error,
    required String stage,
  }) {
    if (!_accept(generation) || _handledFailureGeneration == generation) {
      return;
    }
    _handledFailureGeneration = generation;
    _connectionTimer?.cancel();
    _connectionTimer = null;
    final errorCode = error is RtcException ? error.code : null;
    final message = _errorMessage(error);
    _record(stage, errorCode: errorCode);
    unawaited(_releaseFailedSession(generation));

    if (_autoRetryCount < 1) {
      _autoRetryCount += 1;
      _setState(
        state.copyWith(
          phase: LivePhase.reconnecting,
          audioPlaying: false,
          videoRendering: false,
          talking: false,
          errorMessage: message,
          errorCode: errorCode,
          autoRetryCount: _autoRetryCount,
        ),
      );
      _retryTimer = Timer(
        retryDelay,
        () => unawaited(_retryAfterCurrentOperation(generation)),
      );
      return;
    }

    _setState(
      state.copyWith(
        phase: LivePhase.failed,
        audioPlaying: false,
        videoRendering: false,
        talking: false,
        errorMessage: message,
        errorCode: errorCode,
        autoRetryCount: _autoRetryCount,
      ),
    );
  }

  Future<void> _retryAfterCurrentOperation(int failedGeneration) async {
    final operation = _connectOperation;
    if (operation != null) {
      await operation;
    }
    if (!_accept(failedGeneration) || state.phase != LivePhase.reconnecting) {
      return;
    }
    await _requestConnect(manual: false);
  }

  Future<void> _releaseFailedSession(int failedGeneration) async {
    await _releaseCurrent();
    if (_accept(failedGeneration)) {
      _setState(state.copyWith());
    }
  }

  Future<void> _releaseCurrent() {
    final operation = _releaseOperation;
    if (operation != null) {
      return operation;
    }
    late final Future<void> future;
    future = _releaseCurrentInternal().whenComplete(() {
      if (identical(_releaseOperation, future)) {
        _releaseOperation = null;
      }
    });
    _releaseOperation = future;
    return future;
  }

  Future<void> _releaseCurrentInternal() async {
    _hold = null;
    _inputRequested = false;
    final subscription = _sessionSubscription;
    final session = _session;
    _sessionSubscription = null;
    _heldControl = null;
    _clearControls();
    hardware = const [];
    _session = null;
    try {
      await subscription?.cancel();
    } on Object catch (error) {
      AppLogger.warning('RTC state subscription cleanup failed', data: error);
    }
    if (session == null) {
      return;
    }
    try {
      await _inputOperations;
      await session.stopTalkback();
    } on Object catch (error) {
      AppLogger.warning('RTC talkback cleanup failed', data: error);
    }
    try {
      await session.dispose();
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'RTC session cleanup failed',
        error: error,
        stackTrace: stackTrace,
        data: <String, Object?>{'device_id': deviceId},
      );
    }
  }

  void _mergeSessionDiagnostics(RtcSessionState sessionState) {
    final diagnostics = sessionState.diagnostics;
    if (_seenSessionDiagnostics > diagnostics.length) {
      _seenSessionDiagnostics = 0;
    }
    for (
      var index = _seenSessionDiagnostics;
      index < diagnostics.length;
      index++
    ) {
      final event = diagnostics[index];
      _record('sdk.${event.stage}', errorCode: event.errorCode);
    }
    _seenSessionDiagnostics = diagnostics.length;
  }

  void _record(String stage, {int? errorCode}) {
    final event = RtcDiagnosticEvent(
      stage: stage,
      elapsedMilliseconds: _clock.elapsedMilliseconds,
      errorCode: errorCode,
    );
    _timeline.add(event);
    AppLogger.info(
      'RTC stage',
      data: <String, Object?>{
        'device_id': deviceId,
        'stage': stage,
        'elapsed_ms': event.elapsedMilliseconds,
        'error_code': ?errorCode,
      },
    );
    if (!_closed && mounted) {
      state = state.copyWith(
        diagnostics: List<RtcDiagnosticEvent>.unmodifiable(_timeline),
      );
    }
  }

  String _errorMessage(Object error) {
    if (error is RtcException) {
      return error.message;
    }
    if (error is TimeoutException) {
      return '连接设备超时，请检查设备网络后重试';
    }
    if (error is AppFailure) {
      return DeviceErrorMessages.from(error);
    }
    return '实时连接失败，请稍后重试';
  }

  void _showControlError(String message) {
    if (!_closed && mounted) {
      state = state.copyWith(noticeMessage: message);
    }
  }

  bool _accept(int generation) {
    return !_closed && !_leaving && mounted && generation == _generation;
  }

  void _setState(LiveState next) {
    if (!_closed && mounted) {
      state = next;
    }
  }

  void _cancelTimers() {
    _connectionTimer?.cancel();
    _connectionTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  @override
  void dispose() {
    _stopControl();
    _closed = true;
    _foreground = false;
    ++_generation;
    _cancelTimers();
    unawaited(_releaseCurrent());
    super.dispose();
  }
}

final liveControllerProvider = StateNotifierProvider.autoDispose
    .family<LiveController, LiveState, String>((ref, deviceId) {
      return LiveController(
        deviceId: deviceId,
        deviceRepository: ref.watch(deviceRepositoryProvider),
        runtime: ref.watch(rtcRuntimeProvider),
        sessionFactory: ref.watch(rtcSessionFactoryProvider),
        microphonePermissionGateway: ref.watch(
          microphonePermissionGatewayProvider,
        ),
      );
    });
