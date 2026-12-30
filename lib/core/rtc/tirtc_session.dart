import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/core/rtc/media_contract.dart';
import 'package:thingconnect/core/rtc/rtc_cleanup.dart';
import 'package:thingconnect/core/rtc/rtc_logger.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/core/rtc/talkback_input.dart';
import 'package:tirtc_flutter/tirtc_flutter.dart';

const _tiRtcLogTag = 'thingconnect_flutter';
const _tiRtcErrorInUse = 6026;
const _disposeMaxAttempts = 50;
const _disposeRetryDelay = Duration(milliseconds: 20);
const _videoOutputDisposeRetryPolicy = TiRtcInUseRetryPolicy(
  inUseCode: _tiRtcErrorInUse,
  maxAttempts: _disposeMaxAttempts,
  retryDelay: _disposeRetryDelay,
);

class TiRtcSessionFactory implements RtcSessionFactory {
  const TiRtcSessionFactory();

  @override
  RtcSession create() {
    RtcLog.i(_tiRtcLogTag, 'event=session_create_requested');
    try {
      return TiRtcSession();
    } on Object {
      RtcLog.e(_tiRtcLogTag, 'event=session_create_exception');
      rethrow;
    }
  }
}

class TiRtcSession implements RtcSession, HardwareChannel {
  TiRtcSession()
    : _sessionId = ++_lastSessionId,
      _connection = TiRtcConn(),
      _audioOutput = TiRtcAudioOutput(),
      _videoOutput = TiRtcVideoOutput(),
      _audioInput = TiRtcAudioInput() {
    _logInfo('session_created');
  }

  static var _lastSessionId = 0;

  final int _sessionId;
  final TiRtcConn _connection;
  final TiRtcAudioOutput _audioOutput;
  final TiRtcVideoOutput _videoOutput;
  TiRtcAudioInput _audioInput;
  final _states = StreamController<RtcSessionState>.broadcast();
  final _diagnostics = <RtcDiagnosticEvent>[];
  final _disposeCoordinator = TiRtcDisposeCoordinator();
  final _callbackGeneration = TiRtcCallbackGeneration();

  RtcSessionState _state = const RtcSessionState();
  Stopwatch _clock = Stopwatch();
  Future<void>? _stopOperation;
  var _started = false;
  var _connected = false;
  var _audioAttached = false;
  var _videoAttached = false;
  var _audioSubscribed = false;
  var _videoSubscribed = false;
  var _audioInputBound = false;
  var _audioInputDisposed = false;
  var _audioOutputDisposed = false;
  var _videoOutputDisposed = false;
  var _disposeRequested = false;
  var _videoViewRequested = false;

  bool get _isDisposed => _disposeCoordinator.completed;

  @override
  RtcSessionState get currentState => _state;

  @override
  Stream<RtcSessionState> get states => _states.stream;

  @override
  Widget buildVideoView() {
    if (!_videoViewRequested) {
      _videoViewRequested = true;
      _logInfo('video_view_requested');
      final view = _videoOutput.view();
      _logInfo('video_view_created');
      return view;
    }
    return _videoOutput.view();
  }

  @override
  Future<void> start(RtcSessionConfig config) async {
    if (_disposeRequested || _isDisposed) {
      _logWarning('session_start_rejected', details: 'reason=disposed');
      throw const RtcException(stage: 'start', message: '实时会话已经释放');
    }
    if (_started) {
      _logInfo('session_start_skipped', details: 'reason=already_started');
      return;
    }

    _clock = Stopwatch()..start();
    _diagnostics.clear();
    final generation = _callbackGeneration.advance();
    _started = true;
    _bindCallbacks(generation, config.watchGrant, config.onReceipt);
    _emit(
      const RtcSessionState(phase: RtcSessionPhase.connecting),
      stage: 'session_start',
    );

    try {
      _record('audio_attach_requested');
      _checkCode(
        _audioOutput.attach(
          connection: _connection,
          streamId: MediaContract.remoteAudioStreamId,
        ),
        stage: 'audio_attach',
      );
      _audioAttached = true;
      _record('audio_attached');

      final decoderPreference =
          kDebugMode && defaultTargetPlatform == TargetPlatform.android
          ? TiRtcVideoDecoderPreference.software
          : TiRtcVideoDecoderPreference.auto;
      _record(
        'video_configure_requested',
        details: 'decoder_preference=${decoderPreference.name}',
      );
      _checkCode(
        _videoOutput.setOptions(
          TiRtcVideoOutputOptions(decoderPreference: decoderPreference),
        ),
        stage: 'video_configure',
      );
      _record(
        'video_configured',
        details: 'decoder_preference=${decoderPreference.name}',
      );

      _record('video_attach_requested');
      _checkCode(
        _videoOutput.attach(
          connection: _connection,
          streamId: MediaContract.remoteVideoStreamId,
        ),
        stage: 'video_attach',
      );
      _videoAttached = true;
      _record('video_attached');

      _record('connect_requested');
      _checkCode(
        _connection.connect(remoteId: config.remoteId, token: config.token),
        stage: 'connect_submit',
      );
      _record('connect_submitted');
    } on RtcException catch (error) {
      _fail(error.stage, error.code, error.message);
      rethrow;
    } on Object catch (error, stackTrace) {
      _fail('session_start_exception', null, '实时连接启动失败');
      AppLogger.error(
        'RTC session start threw an exception',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  @override
  Future<void> setMuted({required bool muted}) async {
    _ensureConnected('mute');
    _record(muted ? 'mute_requested' : 'unmute_requested');
    final code = _audioOutput.setVolume(muted ? 0 : 100);
    _checkCode(code, stage: muted ? 'mute' : 'unmute');
    _emit(_state.copyWith(muted: muted), stage: muted ? 'muted' : 'unmuted');
  }

  @override
  Future<void> startTalkback({required bool Function() stillHeld}) async {
    _ensureConnected('talkback_start');
    if (_state.talking) {
      return;
    }

    if (!await hasUsableInput()) {
      throw const RtcException(stage: 'talkback_input', message: '请检查麦克风输入设备');
    }
    if (!stillHeld()) return;
    if (!_audioInputBound) {
      _record('talkback_configure_requested');
      _checkCode(
        await _audioInput.setOptions(
          const TiRtcAudioInputOptions(
            media: 2,
            sampleRate: TiRtcAudioSampleRate.rate8k,
            channels: TiRtcAudioChannelCount.mono,
            aecMode: TiRtcAudioAecMode.enabled,
          ),
        ),
        stage: 'talkback_configure',
      );
      _record('talkback_configured');
      if (!stillHeld()) return;
      _record('talkback_attach_requested');
      _checkCode(
        await _audioInput.attach(
          connection: _connection,
          streamId: MediaContract.talkbackStreamId,
        ),
        stage: 'talkback_attach',
      );
      _audioInputBound = true;
      _record('talkback_attached');
    }

    // Permission or the gesture may have ended during configuration/attach.
    if (!stillHeld()) return;
    _ensureConnected('talkback_start');
    final input = _audioInput;
    final generation = _callbackGeneration.current;
    bindTalkbackInput(
      input,
      current: () =>
          _callbackGeneration.accepts(generation) &&
          identical(input, _audioInput) &&
          !_disposeRequested &&
          _connected &&
          stillHeld(),
      talking: (active) => _emit(
        _state.copyWith(talking: active),
        stage: active ? 'talkback_running' : 'talkback_idle',
      ),
      failed: (code) => _emit(
        _state.copyWith(talking: false),
        stage: code == null ? 'talkback_failed' : 'talkback_error',
        errorCode: code,
        failure: TalkbackFailure(stillHeld),
      ),
    );
    _record('talkback_start_requested');
    _checkCode(await _audioInput.start(), stage: 'talkback_start');
    if (!stillHeld()) {
      await stopTalkback();
      return;
    }
    _record('talkback_start_submitted');
  }

  @override
  Future<void> stopTalkback() async {
    if (!_audioInputBound || _isDisposed) {
      _logInfo(
        'talkback_stop_skipped',
        details: _isDisposed ? 'reason=disposed' : 'reason=not_attached',
      );
      return;
    }
    _audioInput.onStateChanged = null;
    _audioInput.onError = null;
    _record('talkback_stop_requested');
    final code = await _audioInput.stop();
    _checkCode(code, stage: 'talkback_stop');
    if (_audioInput.state != TiRtcInputState.stopped &&
        _audioInput.state != TiRtcInputState.idle) {
      throw StateError('麦克风未停止');
    }
    // A failed SDK input may already report stopped locally. Release its
    // host object and never attach the next attempt to the same input.
    _checkCode(
      await _audioInput.detach(connection: _connection),
      stage: 'talkback_detach',
    );
    _audioInputBound = false;
    _checkCode(await _audioInput.dispose(), stage: 'talkback_dispose');
    _audioInput = TiRtcAudioInput();
    _emit(_state.copyWith(talking: false), stage: 'talkback_stopped');
  }

  @override
  Future<void> stop() {
    if (_isDisposed) {
      _logInfo('session_stop_skipped', details: 'reason=disposed');
      return Future<void>.value();
    }
    final operation = _stopOperation;
    if (operation != null) {
      _logInfo('session_stop_joined');
      return operation;
    }
    _logInfo('session_stop_requested');
    final future = _release();
    _stopOperation = future;
    return future.whenComplete(() => _stopOperation = null);
  }

  Future<void> _release() async {
    if (!_started && !_audioInputBound) {
      _logInfo('session_release_skipped', details: 'reason=not_started');
      return;
    }
    _callbackGeneration.invalidate();
    _emit(
      _state.copyWith(phase: RtcSessionPhase.disposing),
      stage: 'disposing',
    );
    _clearCallbacks();

    if (_audioInputBound) {
      await _cleanupAsync('talkback_stop_cleanup', _audioInput.stop);
      await _cleanupAsync(
        'talkback_detach_cleanup',
        () => _audioInput.detach(connection: _connection),
      );
      _audioInputBound = false;
    }
    if (_videoSubscribed) {
      _cleanupSync(
        'video_unsubscribe_cleanup',
        () => _connection.unsubscribeVideo(
          streamId: MediaContract.remoteVideoStreamId,
        ),
      );
      _videoSubscribed = false;
    }
    if (_audioSubscribed) {
      _cleanupSync(
        'audio_unsubscribe_cleanup',
        () => _connection.unsubscribeAudio(
          streamId: MediaContract.remoteAudioStreamId,
        ),
      );
      _audioSubscribed = false;
    }
    if (_videoAttached) {
      _cleanupSync('video_detach_cleanup', _videoOutput.detach);
      _videoAttached = false;
    }
    if (_audioAttached) {
      _cleanupSync('audio_detach_cleanup', _audioOutput.detach);
      _audioAttached = false;
    }
    _cleanupSync('disconnect_cleanup', _connection.disconnect);

    _started = false;
    _connected = false;
    if (!_disposeRequested) {
      _emit(
        const RtcSessionState(phase: RtcSessionPhase.idle),
        stage: 'stopped',
      );
    }
  }

  @override
  Future<void> dispose() {
    if (_disposeCoordinator.inProgress) {
      _logInfo('session_dispose_joined');
      return _disposeCoordinator.run(_disposeInternal);
    }
    if (_isDisposed) {
      _logInfo('session_dispose_skipped', details: 'reason=disposed');
      return Future<void>.value();
    }
    _logInfo('session_dispose_requested');
    _disposeRequested = true;
    _callbackGeneration.close();
    return _disposeCoordinator.run(_disposeInternal);
  }

  Future<void> _disposeInternal() async {
    await stop();
    _clearCallbacks();
    if (!_audioInputDisposed) {
      await _cleanupDisposeAsync('talkback_dispose', _audioInput.dispose);
      _audioInputDisposed = true;
    }
    if (!_videoOutputDisposed) {
      await _cleanupVideoOutputDispose(
        'video_output_dispose',
        _videoOutput.dispose,
      );
      _videoOutputDisposed = true;
    }
    if (!_audioOutputDisposed) {
      _cleanupDisposeSync('audio_output_dispose', _audioOutput.dispose);
      _audioOutputDisposed = true;
    }
    _cleanupDisposeSync('connection_dispose', _connection.dispose);
    _emit(
      _state.copyWith(
        phase: RtcSessionPhase.disposed,
        audioPlaying: false,
        videoRendering: false,
        talking: false,
      ),
      stage: 'disposed',
    );
    await _states.close();
  }

  @override
  bool sendHardware(Map<String, Object> command) {
    if (!_connected ||
        _disposeRequested ||
        _isDisposed ||
        _state.phase != RtcSessionPhase.connected) {
      return false;
    }
    return _connection.sendCommand(
          commandId: 0x18004,
          data: Uint8List.fromList(utf8.encode(jsonEncode(command))),
        ) ==
        0;
  }

  void _bindCallbacks(
    int generation,
    String? grant,
    void Function(List<int>)? receipt,
  ) {
    var connecting = true;
    var waiting = false;
    bool acceptsCallback() {
      return _callbackGeneration.accepts(generation) &&
          !_disposeRequested &&
          !_isDisposed;
    }

    _connection.onCommand = (id, bytes) {
      if (!acceptsCallback()) return;
      if (id == 0x18005 && _connected) {
        receipt?.call(bytes);
        return;
      }

      if (!waiting ||
          !acceptsCallback() ||
          id != 0x18001 ||
          _state.phase != RtcSessionPhase.connecting) {
        return;
      }
      waiting = false;
      if (admissionAccepted(bytes)) {
        _onConnected();
      } else {
        _fail('watch_admission', null, '设备拒绝观看，请重新连接');
      }
    };
    _connection.onStateChanged = (connectionState, errorCode) {
      if (!acceptsCallback()) {
        return;
      }
      _record(
        'connection_${connectionState.name}',
        errorCode: errorCode == 0 ? null : errorCode,
      );
      switch (connectionState) {
        case TiRtcConnState.idle:
          break;
        case TiRtcConnState.connecting:
          _emit(
            _state.copyWith(phase: RtcSessionPhase.connecting),
            stage: 'connecting',
          );
        case TiRtcConnState.connected:
          if (!connecting) return;
          connecting = false;
          if (grant == null) {
            _onConnected();
            return;
          }
          waiting = true;
          final code = _connection.sendCommand(
            commandId: 0x18000,
            data: Uint8List.fromList(
              utf8.encode(jsonEncode({'watch_grant': grant})),
            ),
          );
          if (code != 0) {
            waiting = false;
            _fail('watch_admission', code, '观看授权发送失败');
          }
        case TiRtcConnState.disconnected:
          waiting = false;
          _connected = false;
          _fail(
            'disconnected',
            errorCode == 0 ? null : errorCode,
            errorCode == 0
                ? '实时连接已断开'
                : '实时连接已断开：${TiRtc.errorToString(errorCode)} ($errorCode)',
          );
      }
    };
    _audioOutput.onStateChanged = (audioState) {
      if (!acceptsCallback()) {
        return;
      }
      _record('audio_output_${audioState.name}');
      switch (audioState) {
        case TiRtcAudioOutputState.idle:
        case TiRtcAudioOutputState.buffering:
        case TiRtcAudioOutputState.paused:
        case TiRtcAudioOutputState.completed:
          _emit(_state.copyWith(audioPlaying: false));
        case TiRtcAudioOutputState.playing:
          _emit(_state.copyWith(audioPlaying: true), stage: 'audio_playing');
        case TiRtcAudioOutputState.failed:
          _fail('audio_output', null, '远端音频播放失败');
      }
    };
    _audioOutput.onError = (code) {
      if (acceptsCallback()) {
        _fail(
          'audio_output',
          code,
          '远端音频播放失败：${TiRtc.errorToString(code)} ($code)',
        );
      }
    };
    _videoOutput.onStateChanged = (videoState) {
      if (!acceptsCallback()) {
        return;
      }
      _record('video_output_${videoState.name}');
      switch (videoState) {
        case TiRtcVideoOutputState.idle:
        case TiRtcVideoOutputState.buffering:
        case TiRtcVideoOutputState.paused:
        case TiRtcVideoOutputState.completed:
          _emit(_state.copyWith(videoRendering: false));
        case TiRtcVideoOutputState.rendering:
          _emit(
            _state.copyWith(videoRendering: true),
            stage: 'video_rendering',
          );
        case TiRtcVideoOutputState.failed:
          _fail('video_output', null, '远端视频播放失败');
      }
    };
    _videoOutput.onRenderSizeChanged = (size) {
      if (acceptsCallback()) {
        if (size.isFinite &&
            !size.isEmpty &&
            size.aspectRatio != _state.videoAspectRatio) {
          _emit(_state.copyWith(videoAspectRatio: size.aspectRatio));
        }
        _record(
          'video_render_size',
          details: 'width=${size.width.round()} height=${size.height.round()}',
        );
      }
    };
    _videoOutput.onError = (code) {
      if (acceptsCallback()) {
        _fail(
          'video_output',
          code,
          '远端视频播放失败：${TiRtc.errorToString(code)} ($code)',
        );
      }
    };
  }

  void _onConnected() {
    _connected = true;
    _record('connected');
    try {
      _checkCode(_audioOutput.setVolume(0), stage: 'mute');
      _record('audio_subscribe_requested');
      _checkCode(
        _connection.subscribeAudio(streamId: MediaContract.remoteAudioStreamId),
        stage: 'audio_subscribe',
      );
      _audioSubscribed = true;
      _record('audio_subscribed');
      _record('video_subscribe_requested');
      _checkCode(
        _connection.subscribeVideo(streamId: MediaContract.remoteVideoStreamId),
        stage: 'video_subscribe',
      );
      _videoSubscribed = true;
      _emit(
        _state.copyWith(
          phase: RtcSessionPhase.connected,
          muted: true,
          errorCode: null,
          errorMessage: null,
        ),
        stage: 'video_subscribed',
      );
    } on RtcException catch (error) {
      _fail(error.stage, error.code, error.message);
    }
  }

  void _ensureConnected(String stage) {
    if (!_connected || _state.phase != RtcSessionPhase.connected) {
      _logWarning(
        'operation_rejected',
        details: 'stage=$stage reason=not_connected',
      );
      throw RtcException(stage: stage, message: '实时连接尚未就绪');
    }
  }

  void _checkCode(int code, {required String stage}) {
    if (code == 0) {
      return;
    }
    final nativeError = TiRtc.errorToString(code);
    _logWarning(
      'native_operation_failed',
      details: 'stage=$stage code=$code native_error=$nativeError',
    );
    AppLogger.warning(
      'RTC native operation failed',
      data: <String, Object?>{
        'stage': stage,
        'error_code': code,
        'native_error': nativeError,
      },
    );
    throw RtcException(
      stage: stage,
      code: code,
      message: '${_stageLabel(stage)}失败，请稍后重试',
    );
  }

  String _stageLabel(String stage) {
    return switch (stage) {
      'audio_attach' => '音频输出挂载',
      'video_configure' => '视频解码配置',
      'video_attach' => '视频输出挂载',
      'connect_submit' => '连接请求',
      'audio_subscribe' => '音频订阅',
      'video_subscribe' => '视频订阅',
      'talkback_configure' => '对讲参数配置',
      'talkback_attach' => '对讲输入挂载',
      'talkback_start' => '对讲启动',
      'talkback_stop' => '对讲停止',
      'mute' => '静音',
      'unmute' => '恢复声音',
      _ => '实时操作',
    };
  }

  void _fail(String stage, int? code, String message) {
    _connected = false;
    _logError(
      'session_failed',
      details: 'stage=$stage error_code=${code ?? 'none'}',
    );
    _emit(
      _state.copyWith(
        phase: RtcSessionPhase.failed,
        audioPlaying: false,
        videoRendering: false,
        talking: false,
        errorCode: code,
        errorMessage: message,
      ),
      stage: stage,
      errorCode: code,
    );
  }

  void _recordCleanupCode(String stage, int code) {
    _record(stage, errorCode: code == 0 ? null : code);
    if (code != 0) {
      AppLogger.warning(
        'RTC cleanup returned an error',
        data: <String, Object?>{'stage': stage, 'error_code': code},
      );
    }
  }

  Future<void> _cleanupAsync(
    String stage,
    Future<int> Function() operation,
  ) async {
    _record('${stage}_requested');
    try {
      _recordCleanupCode(stage, await operation());
    } on Object catch (error, stackTrace) {
      _recordCleanupException(stage, error, stackTrace);
    }
  }

  void _cleanupSync(String stage, int Function() operation) {
    _record('${stage}_requested');
    try {
      _recordCleanupCode(stage, operation());
    } on Object catch (error, stackTrace) {
      _recordCleanupException(stage, error, stackTrace);
    }
  }

  Future<void> _cleanupDisposeAsync(
    String stage,
    Future<int> Function() operation,
  ) async {
    _record('${stage}_requested');
    try {
      _recordCleanupCode(stage, await operation());
    } on Object catch (error, stackTrace) {
      _recordCleanupException(stage, error, stackTrace);
    }
  }

  void _cleanupDisposeSync(String stage, int Function() operation) {
    _record('${stage}_requested');
    try {
      _recordCleanupCode(stage, operation());
    } on Object catch (error, stackTrace) {
      _recordCleanupException(stage, error, stackTrace);
    }
  }

  Future<void> _cleanupVideoOutputDispose(
    String stage,
    int Function() operation,
  ) async {
    _record('${stage}_requested');
    try {
      _recordCleanupCode(
        stage,
        await _videoOutputDisposeRetryPolicy.run(operation),
      );
    } on Object catch (error, stackTrace) {
      _recordCleanupException(stage, error, stackTrace);
    }
  }

  void _recordCleanupException(
    String stage,
    Object error,
    StackTrace stackTrace,
  ) {
    _record(stage);
    _logError('cleanup_exception', details: 'stage=$stage');
    AppLogger.error(
      'RTC cleanup threw an exception',
      error: error,
      stackTrace: stackTrace,
      data: <String, Object?>{'stage': stage},
    );
  }

  void _record(String stage, {int? errorCode, String? details}) {
    final elapsedMilliseconds = _clock.elapsedMilliseconds;
    _diagnostics.add(
      RtcDiagnosticEvent(
        stage: stage,
        elapsedMilliseconds: elapsedMilliseconds,
        errorCode: errorCode,
      ),
    );
    final stageDetails =
        'stage=$stage${errorCode == null ? '' : ' error_code=$errorCode'}'
        '${details == null ? '' : ' $details'}';
    if (errorCode == null) {
      _logInfo('session_stage', details: stageDetails);
    } else {
      _logWarning('session_stage', details: stageDetails);
    }
  }

  void _logInfo(String event, {String? details}) {
    RtcLog.i(_tiRtcLogTag, _logMessage(event, details));
  }

  void _logWarning(String event, {String? details}) {
    RtcLog.w(_tiRtcLogTag, _logMessage(event, details));
  }

  void _logError(String event, {String? details}) {
    RtcLog.e(_tiRtcLogTag, _logMessage(event, details));
  }

  String _logMessage(String event, String? details) {
    return 'event=$event session_id=$_sessionId '
        'generation=${_callbackGeneration.current} '
        'elapsed_ms=${_clock.elapsedMilliseconds}'
        '${details == null ? '' : ' $details'}';
  }

  void _emit(
    RtcSessionState next, {
    String? stage,
    int? errorCode,
    TalkbackFailure? failure,
  }) {
    if (_states.isClosed) {
      return;
    }
    if (stage != null) {
      _record(stage, errorCode: errorCode);
    }
    _state = next.copyWith(
      diagnostics: List<RtcDiagnosticEvent>.unmodifiable(_diagnostics),
    );
    _states.add(
      failure == null ? _state : _state.copyWith(talkbackFailure: failure),
    );
  }

  void _clearCallbacks() {
    _connection.onStateChanged = null;
    _connection.onCommand = null;
    _connection.onStreamMessage = null;
    _audioOutput.onStateChanged = null;
    _audioOutput.onError = null;
    _videoOutput.onStateChanged = null;
    _videoOutput.onRenderSizeChanged = null;
    _videoOutput.onError = null;
    _audioInput.onStateChanged = null;
    _audioInput.onError = null;
  }
}

final rtcSessionFactoryProvider = Provider<RtcSessionFactory>((ref) {
  return const TiRtcSessionFactory();
});

bool admissionAccepted(List<int> bytes) {
  try {
    final response = jsonDecode(utf8.decode(bytes));
    return response is Map && response['ok'] == true;
  } on FormatException {
    return false;
  }
}
