import 'package:flutter/widgets.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';

class RtcSessionConfig {
  const RtcSessionConfig({
    required this.appId,
    required this.remoteId,
    this.watchGrant,
    this.onReceipt,
    required this.token,
  });

  final String appId;
  final String remoteId;
  final String? watchGrant;
  final void Function(List<int>)? onReceipt;
  final String token;
}

abstract interface class HardwareChannel {
  bool sendHardware(Map<String, Object> command);
}

abstract interface class RtcSession {
  Stream<RtcSessionState> get states;

  RtcSessionState get currentState;

  Widget buildVideoView();

  Future<void> start(RtcSessionConfig config);

  Future<void> setMuted({required bool muted});

  Future<void> startTalkback({required bool Function() stillHeld});

  Future<void> stopTalkback();

  Future<void> stop();

  Future<void> dispose();
}

abstract interface class RtcSessionFactory {
  RtcSession create();
}

class RtcException implements Exception {
  const RtcException({required this.stage, required this.message, this.code});

  final String stage;
  final String message;
  final int? code;

  @override
  String toString() => message;
}
