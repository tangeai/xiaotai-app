import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tirtc_flutter/tirtc_flutter.dart';

/// Unknown routes (including inactive audio sessions) are left to the SDK.
Future<bool> hasUsableInput() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.iOS &&
          defaultTargetPlatform != TargetPlatform.android)) {
    return true;
  }
  try {
    final snapshot = await const MethodChannel('xiaotai/audio_input')
        .invokeMapMethod<String, int>('inspect')
        .timeout(const Duration(milliseconds: 500));
    return snapshot?['devices'] != 0 && snapshot?['channels'] != 0;
  } on Exception {
    return true;
  }
}

/// Each capture owns its callbacks. A failure is terminal even if running
/// or a second error arrives before the controller drains the stream.
void bindTalkbackInput(
  TiRtcAudioInput input, {
  required bool Function() current,
  required void Function(bool) talking,
  required void Function(int?) failed,
}) {
  var terminal = false;
  void fail(int? code) {
    if (terminal || !current()) return;
    terminal = true;
    failed(code);
  }

  input.onStateChanged = (state) {
    if (terminal || !current()) return;
    switch (state) {
      case TiRtcInputState.running:
        talking(true);
      case TiRtcInputState.failed:
        fail(null);
      case TiRtcInputState.idle:
      case TiRtcInputState.stopped:
        talking(false);
    }
  };
  input.onError = (code, _) => fail(code);
}
