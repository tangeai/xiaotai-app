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
    this.retryDelay = const Duration(seconds: 1),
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
  final _pending = <String, ({HardwareKey key, String action, int press})>{};
  final _holds = <String, ({HardwareKey key, int press})>{};
  final activeControls = <String, bool>{};
  final interruption = ValueNotifier<String?>(null);
  String? feedback;
  bool warning = false;
  Timer? _feedbackTimer;
  int _seq = 0;
  int get generation => _generation;

  void _clearControls() {
    _feedbackTimer?.cancel();
    feedback = null;
    _pending.clear();
    _holds.clear();
    activeControls.clear();
    controlView = null;
  }

  void toast(String message, {bool error = false}) {
    if (_closed || _leaving) return;
    feedback = message;
    warning = error;
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(milliseconds: 2500), () {
      feedback = null;
      _setState(state.copyWith());
    });
    _setState(state.copyWith());
  }

  void _receipt(int epoch, List<int> bytes) {
    if (!_accept(epoch) || !state.isConnected || bytes.length > 4096) return;
    try {
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map) return;
      final req = data['req_id'];
      final item = _pending[req];
      if (item == null || item.key.id != data['control']) return;
      _pending.remove(req);
      final key = item.key;
      final msg = data['message'];
      final inactive =
          data['code'].toString() == '4001' ||
          msg.toString().toLowerCase().contains('hold not active');
      final failed = data['ok'] == false || inactive;
      if (item.action == 'click') {
        if (data['active'] case final bool active) {
          activeControls[key.id] = active;
        }
        toast(
          inactive
              ? '操作已自动停止，请松手后重按'
              : msg is String && msg.isNotEmpty
              ? String.fromCharCodes(msg.runes.take(160))
              : failed
              ? '操作失败'
              : '操作成功',
          error: failed,
        );
        return;
      }
      if (item.action == 'hold_stop') {
        if (failed && !inactive) toast('停止指令未确认', error: true);
        return;
      }
      if (_holds[key.group]?.press != item.press) return;
      if (failed) _interrupt(key);
    } on FormatException {
      return;
    }
  }

  void _interrupt(HardwareKey key) {
    _holds.remove(key.group);
    _pending.removeWhere((_, r) => r.key.group == key.group);
    interruption.value = null;
    interruption.value = key.group;
    activeControls.remove(key.id);
    toast('操作已自动停止，请松手后重按', error: true);
  }

  void _stopControl() {
    for (final hold in _holds.values.toList()) {
      sendControl(hold.key, 'hold_stop');
    }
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
    if (action != 'hold_stop' &&
        (state.inCall || state.talking || talkHeld || state.locked)) {
      return false;
    }
    final group = key.group;
    final hold = _holds[group];
    if ((action == 'hold_ping' || action == 'hold_stop') && hold?.key != key) {
      return false;
    }
    if (action == 'hold_start' && hold?.key == key) return false;
    // Preserve the start and every outstanding ping for this press, but bound
    // the window when a peer stops acknowledging commands.
    if (action == 'hold_ping' &&
        _pending.values
                .where((r) => r.key.group == group && r.action == 'hold_ping')
                .length >=
            5) {
      sendControl(key, 'hold_stop');
      _interrupt(key);
      return false;
    }
    final seq = ++_seq;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final req = 'ctl-$seq-$ts';
    if (action != 'hold_ping') {
      _pending.removeWhere((_, r) => r.key.group == group);
    }
    final press = action == 'hold_start' ? seq : hold?.press ?? seq;
    _pending[req] = (key: key, action: action, press: press);
    if (action == 'hold_start') _holds[group] = (key: key, press: press);
    if (action == 'hold_stop') _holds.remove(group);
    bool sent;
    try {
      sent = (channel as HardwareChannel).sendHardware({
        'req_id': req,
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
    if (!sent) {
      _pending.remove(req);
      if (action == 'hold_start') {
        _holds.remove(group);
        if (hold != null) {
          _holds[group] = hold;
          sendControl(hold.key, 'hold_stop');
        }
      }
      toast('控制发送失败，请检查连接', error: true);
    }
    return sent;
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
  bool _stopQueued = false;
  static const _inputHint = '对讲失败，请检查麦克风权限或输入设备后重试';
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
    if (state.blocked || state.locked) return Future.value();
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
    if (!_accept(generation) || state.locked) {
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
      _stopQueued = false;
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
        state.locked ||
        state.inCall ||
        talkHeld ||
        session == null ||
        !state.isConnected ||
        session.currentState.phase != RtcSessionPhase.connected) {
      return;
    }
    _stopControl();
    final hold = Object();
    _hold = hold;
    _setState(state.copyWith(talking: false, noticeMessage: null));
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
              noticeMessage: '需要麦克风权限才能开启对讲，请重试授权',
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
        _stopQueued = false;
        try {
          await session
              .startTalkback(stillHeld: current)
              .timeout(const Duration(seconds: 5));
        } on TimeoutException {
          if (identical(session, _session)) _lockInput();
        } on Object {
          if (current()) {
            // The host may already have partially started capture.
            unawaited(endTalkback());
            _showControlError(_inputHint);
          }
        }
      }));
    } on Object {
      if (current()) {
        _hold = null;
        _showControlError(_inputHint);
      }
    }
  }

  Future<void> endTalkback() {
    _hold = null;
    _inputRequested = false;
    final session = _session;
    if (session == null) return Future<void>.value();
    if (!_closed) _setState(state.copyWith(talking: false));
    if (_stopQueued) return _inputOperations;
    _stopQueued = true;
    return _inputOperations = _inputOperations.then((_) async {
      try {
        await _stopInput(session);
      } on Object {
        _lockInput();
      }
    });
  }

  Future<void> _stopInput(RtcSession session) async {
    await session.stopTalkback().timeout(const Duration(seconds: 2));
    if (session.currentState.talking) throw StateError('麦克风仍在使用');
  }

  void _lockInput() {
    _hold = null;
    _inputRequested = false;
    if (!_closed && mounted && !state.locked) {
      _cancelTimers();
      _setState(
        state.copyWith(
          locked: true,
          talking: false,
          phase: LivePhase.failed,
          muted: true,
          videoRendering: false,
          audioPlaying: false,
          errorMessage: '对讲已锁，请退出实时查看',
        ),
      );
      if (_session != null) unawaited(_releaseCurrent());
    }
  }

  Future<bool> openMicrophoneSettings() {
    return _microphonePermissionGateway.openSettings();
  }

  Future<RtcLogUploadResult> uploadLogs() => _runtime.uploadLogs();

  Future<RtcLogExportResult> exportAppLogs() => _runtime.exportAppLogs();

  // A system permission sheet can make the app inactive. Cancel the
  // intent immediately but keep playback until an actual background event.
  void inactive() {
    if (_permission != null && !_inputRequested) {
      _foreground = false;
      _stopControl();
      _hold = null;
      _setState(
        state.copyWith(talking: false, noticeMessage: '授权结束后，请再次点击开启对讲'),
      );
      return;
    }
    unawaited(pause());
  }

  Future<void> pause() {
    _stopControl();
    _foreground = false;
    if (_closed ||
        _leaving ||
        state.blocked ||
        state.phase == LivePhase.paused) {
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
        muted: true,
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
    if (_closed ||
        _leaving ||
        !_foreground ||
        state.isConnected ||
        state.blocked) {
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
    if (!_closed && mounted && state.talking) {
      _setState(state.copyWith(talking: false));
    }
  }

  void _handleSessionState({
    required int generation,
    required RtcSessionState sessionState,
  }) {
    if (!_accept(generation) || _session == null) {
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
    final failure = sessionState.talkbackFailure;
    if (failure != null && (!_inputRequested || !failure.stillHeld())) return;
    if (talkHeld &&
        (failure != null ||
            sessionState.phase != RtcSessionPhase.connected ||
            (state.talking && !sessionState.talking))) {
      unawaited(endTalkback());
    }
    if (sessionState.phase == RtcSessionPhase.connected) {
      if (sessionState.videoRendering) _autoRetryCount = 0;
      if (_autoRetryCount == 0) {
        _connectionTimer?.cancel();
        _connectionTimer = null;
      }
    }
    final nextPhase = switch (sessionState.phase) {
      RtcSessionPhase.connecting => LivePhase.connecting,
      RtcSessionPhase.connected => LivePhase.connected,
      _ => state.phase,
    };
    _setState(
      state.copyWith(
        phase: nextPhase,
        autoRetryCount: _autoRetryCount,
        audioPlaying: sessionState.audioPlaying,
        videoRendering: sessionState.videoRendering,
        muted: sessionState.muted,
        talking: _inputRequested && talkHeld && sessionState.talking,
        errorMessage: nextPhase == LivePhase.connected
            ? null
            : state.errorMessage,
        errorCode: nextPhase == LivePhase.connected ? null : state.errorCode,
        noticeMessage: failure != null
            ? _inputHint
            : sessionState.errorMessage ?? state.noticeMessage,
      ),
    );
  }

  VoidCallback? freezeFrame;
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
    final errorCode = error is RtcException
        ? error.code
        : error is AppFailure
        ? error.businessCode ?? error.httpStatus
        : null;
    final denied =
        const [403, 404, 40300, 4004, 4040, 40401].contains(errorCode) ||
        error is AppFailure &&
            (error.kind == FailureKind.forbidden ||
                const [403, 404].contains(error.httpStatus));
    final message = denied ? "设备不存在或无权查看" : _errorMessage(error);
    _record(stage, errorCode: errorCode);
    if (!denied && state.videoRendering && _foreground) freezeFrame?.call();
    unawaited(_releaseFailedSession(generation));

    if (!denied && !state.locked && _foreground && _autoRetryCount < 3) {
      _autoRetryCount += 1;
      _setState(
        state.copyWith(
          phase: LivePhase.reconnecting,
          muted: true,
          audioPlaying: false,
          videoRendering: false,
          talking: false,
          errorMessage: message,
          errorCode: errorCode,
          autoRetryCount: _autoRetryCount,
        ),
      );
      _retryTimer = Timer(
        retryDelay * (1 << (_autoRetryCount - 1)),
        () => unawaited(_retryAfterCurrentOperation(generation)),
      );
      return;
    }

    _setState(
      state.copyWith(
        phase: LivePhase.failed,
        blocked: denied,
        muted: true,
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
    final drain = _pending.values.any((r) => r.action == 'hold_stop');
    _sessionSubscription = null;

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
      await _inputOperations.timeout(const Duration(seconds: 3));
      if (!_stopQueued) await _stopInput(session);
    } on Object catch (error) {
      _lockInput();
      AppLogger.warning('RTC talkback cleanup failed', data: error);
    }
    try {
      if (drain) await Future<void>.delayed(const Duration(milliseconds: 80));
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
    interruption.dispose();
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
