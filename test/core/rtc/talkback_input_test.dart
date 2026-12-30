import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/rtc/talkback_input.dart';
import 'package:tirtc_flutter/tirtc_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    test('REQ-TALK-01 $platform rejects only known invalid inputs', () async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const channel = MethodChannel('xiaotai/audio_input');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Map<String, int>? snapshot;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'inspect');
        return snapshot;
      });
      expect(await hasUsableInput(), isTrue);
      snapshot = {'devices': 0};
      expect(await hasUsableInput(), isFalse);
      snapshot = {'devices': 1, 'channels': 0};
      expect(await hasUsableInput(), isFalse);
      snapshot = {'devices': 1};
      expect(await hasUsableInput(), isTrue);
      snapshot = {'devices': 1, 'channels': 2};
      expect(await hasUsableInput(), isTrue);
      messenger.setMockMethodCallHandler(channel, null);
      expect(await hasUsableInput(), isTrue);
    });
  }
  for (final path in [
    'failed',
    'onError',
    'failed+onError',
    'onError+failed',
  ]) {
    test('TC-APP-TALK-005 SDK $path is terminal', () {
      final input = TiRtcAudioInput();
      final events = <Object?>[];
      var active = false;
      bindTalkbackInput(
        input,
        current: () => active,
        talking: events.add,
        failed: events.add,
      );
      input.onError!(6110, 'Input failed');
      input.onStateChanged!(TiRtcInputState.running);
      expect(events, isEmpty);
      active = true;
      for (final event in path.split('+')) {
        if (event == 'failed') {
          input.onStateChanged!(TiRtcInputState.failed);
        } else {
          input.onError!(6110, 'Invalid format');
        }
      }
      input.onStateChanged!(TiRtcInputState.running);
      input.onStateChanged!(TiRtcInputState.stopped);
      input.onError!(6110, 'Input failed');
      expect(events, [path.startsWith('failed') ? null : 6110]);
    });
  }
}
