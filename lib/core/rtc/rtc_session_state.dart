enum RtcSessionPhase {
  idle,
  connecting,
  connected,
  failed,
  disposing,
  disposed,
}

class RtcDiagnosticEvent {
  const RtcDiagnosticEvent({
    required this.stage,
    required this.elapsedMilliseconds,
    this.errorCode,
  });

  final String stage;
  final int elapsedMilliseconds;
  final int? errorCode;
}

/// One stream event, never inherited by subsequent media snapshots.
class TalkbackFailure {
  const TalkbackFailure(this.stillHeld);
  final bool Function() stillHeld;
}

class RtcSessionState {
  const RtcSessionState({
    this.phase = RtcSessionPhase.idle,
    this.audioPlaying = false,
    this.videoRendering = false,
    this.videoAspectRatio,
    this.muted = false,
    this.talking = false,
    this.talkbackFailure,
    this.errorCode,
    this.errorMessage,
    this.diagnostics = const <RtcDiagnosticEvent>[],
  });

  final RtcSessionPhase phase;
  final bool audioPlaying;
  final bool videoRendering;
  final double? videoAspectRatio;
  final bool muted;
  final bool talking;
  final TalkbackFailure? talkbackFailure;
  final int? errorCode;
  final String? errorMessage;
  final List<RtcDiagnosticEvent> diagnostics;

  RtcSessionState copyWith({
    RtcSessionPhase? phase,
    bool? audioPlaying,
    bool? videoRendering,
    double? videoAspectRatio,
    bool? muted,
    bool? talking,
    TalkbackFailure? talkbackFailure,
    Object? errorCode = _notProvided,
    Object? errorMessage = _notProvided,
    List<RtcDiagnosticEvent>? diagnostics,
  }) {
    return RtcSessionState(
      phase: phase ?? this.phase,
      audioPlaying: audioPlaying ?? this.audioPlaying,
      videoRendering: videoRendering ?? this.videoRendering,
      videoAspectRatio: videoAspectRatio ?? this.videoAspectRatio,
      muted: muted ?? this.muted,
      talking: talking ?? this.talking,
      talkbackFailure: talkbackFailure,
      errorCode: identical(errorCode, _notProvided)
          ? this.errorCode
          : errorCode as int?,
      errorMessage: identical(errorMessage, _notProvided)
          ? this.errorMessage
          : errorMessage as String?,
      diagnostics: diagnostics ?? this.diagnostics,
    );
  }
}

const _notProvided = Object();
