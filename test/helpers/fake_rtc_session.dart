import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';
import 'package:thingconnect/core/rtc/rtc_session_state.dart';

class FakeRtcSession implements RtcSession {
  FakeRtcSession({this.autoConnect = true, this.closeOnDispose = true});

  final _states = StreamController<RtcSessionState>.broadcast();
  RtcSessionState _currentState = const RtcSessionState();

  final bool autoConnect;
  final bool closeOnDispose;
  final calls = <String>[];
  RtcSessionConfig? startConfig;
  Object? startError;

  @override
  RtcSessionState get currentState => _currentState;

  @override
  Stream<RtcSessionState> get states => _states.stream;

  @override
  Widget buildVideoView() => const SizedBox.expand();

  @override
  Future<void> start(RtcSessionConfig config) async {
    calls.add('start');
    startConfig = config;
    final error = startError;
    if (error != null) {
      throw error;
    }
    if (autoConnect) {
      emit(const RtcSessionState(phase: RtcSessionPhase.connected));
    }
  }

  @override
  Future<void> setMuted({required bool muted}) async {
    calls.add('setMuted:$muted');
    emit(_currentState.copyWith(muted: muted));
  }

  @override
  Future<void> startTalkback({required bool Function() stillHeld}) async {
    if (!stillHeld()) return;
    calls.add('startTalkback');
    emit(_currentState.copyWith(talking: true));
  }

  @override
  Future<void> stopTalkback() async {
    calls.add('stopTalkback');
    emit(_currentState.copyWith(talking: false));
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    emit(const RtcSessionState(phase: RtcSessionPhase.disposed));
    if (closeOnDispose) {
      await _states.close();
    }
  }

  void emit(RtcSessionState value) {
    _currentState = value;
    _states.add(value);
  }

  Future<void> close() => _states.close();
}
