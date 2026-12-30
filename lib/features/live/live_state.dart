import 'package:thingconnect/core/rtc/rtc_session_state.dart';
import 'package:thingconnect/features/devices/device_models.dart';

enum LivePhase {
  idle,
  fetchingToken,
  initializing,
  connecting,
  connected,
  reconnecting,
  paused,
  failed,
  disposed,
}

enum LiveMicrophoneIssue { none, denied, permanentlyDenied }

class LiveState {
  const LiveState({
    this.phase = LivePhase.idle,
    this.inCall = false,
    this.locked = false,
    this.blocked = false,
    this.streamProfile,
    this.audioPlaying = false,
    this.videoRendering = false,
    this.muted = false,
    this.talking = false,
    this.microphoneIssue = LiveMicrophoneIssue.none,
    this.errorMessage,
    this.errorCode,
    this.noticeMessage,
    this.autoRetryCount = 0,
    this.diagnostics = const <RtcDiagnosticEvent>[],
  });

  final LivePhase phase;
  final bool inCall, locked, blocked;
  final StreamProfile? streamProfile;
  final bool audioPlaying;
  final bool videoRendering;
  final bool muted;
  final bool talking;
  final LiveMicrophoneIssue microphoneIssue;
  final String? errorMessage;
  final int? errorCode;
  final String? noticeMessage;
  final int autoRetryCount;
  final List<RtcDiagnosticEvent> diagnostics;

  bool get isConnected => phase == LivePhase.connected;
  bool get canRetry => phase == LivePhase.failed || phase == LivePhase.paused;
  bool get isBusy => switch (phase) {
    LivePhase.fetchingToken ||
    LivePhase.initializing ||
    LivePhase.connecting ||
    LivePhase.reconnecting => true,
    _ => false,
  };

  String get statusLabel => switch (phase) {
    LivePhase.idle => '准备连接',
    LivePhase.fetchingToken => '正在获取连接凭证',
    LivePhase.initializing => '正在初始化实时服务',
    LivePhase.connecting => '正在连接设备',
    LivePhase.reconnecting => '连接中断，正在重试',
    LivePhase.paused => '连接已暂停',
    LivePhase.failed => '连接失败',
    LivePhase.disposed => '连接已释放',
    LivePhase.connected when videoRendering && audioPlaying => '画面与声音已就绪',
    LivePhase.connected when videoRendering => '画面已连接',
    LivePhase.connected when audioPlaying => '声音已连接，等待画面',
    LivePhase.connected => '已连接，等待媒体',
  };

  LiveState copyWith({
    LivePhase? phase,
    bool? inCall,
    bool? locked,
    bool? blocked,
    Object? streamProfile = _notProvided,
    bool? audioPlaying,
    bool? videoRendering,
    bool? muted,
    bool? talking,
    LiveMicrophoneIssue? microphoneIssue,
    Object? errorMessage = _notProvided,
    Object? errorCode = _notProvided,
    Object? noticeMessage = _notProvided,
    int? autoRetryCount,
    List<RtcDiagnosticEvent>? diagnostics,
  }) {
    return LiveState(
      phase: phase ?? this.phase,
      inCall: inCall ?? this.inCall,
      locked: locked ?? this.locked,
      blocked: blocked ?? this.blocked,
      streamProfile: identical(streamProfile, _notProvided)
          ? this.streamProfile
          : streamProfile as StreamProfile?,
      audioPlaying: audioPlaying ?? this.audioPlaying,
      videoRendering: videoRendering ?? this.videoRendering,
      muted: muted ?? this.muted,
      talking: talking ?? this.talking,
      microphoneIssue: microphoneIssue ?? this.microphoneIssue,
      errorMessage: identical(errorMessage, _notProvided)
          ? this.errorMessage
          : errorMessage as String?,
      errorCode: identical(errorCode, _notProvided)
          ? this.errorCode
          : errorCode as int?,
      noticeMessage: identical(noticeMessage, _notProvided)
          ? this.noticeMessage
          : noticeMessage as String?,
      autoRetryCount: autoRetryCount ?? this.autoRetryCount,
      diagnostics: diagnostics ?? this.diagnostics,
    );
  }
}

const _notProvided = Object();
