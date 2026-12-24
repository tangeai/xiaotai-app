import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/rtc/rtc_runtime.dart';
import 'package:thingconnect/core/rtc/rtc_session.dart';

void main() {
  test(
    'coalesces concurrent initialization with the same configuration',
    () async {
      final adapter = _FakeRuntimeAdapter();
      final pending = Completer<int>();
      adapter.results.add(pending.future);
      final runtime = TiRtcRuntime(adapter, consoleLogEnabled: false);

      final first = runtime.ensureInitialized(appId: 'app-1');
      final second = runtime.ensureInitialized(appId: 'app-1');

      expect(adapter.callCount, 1);
      pending.complete(0);
      await Future.wait(<Future<void>>[first, second]);

      await runtime.ensureInitialized(appId: 'app-1');
      expect(adapter.callCount, 1);
    },
  );

  test('allows initialization retry after a native failure', () async {
    final adapter = _FakeRuntimeAdapter()
      ..results.addAll(<Future<int>>[
        Future<int>.value(1201),
        Future<int>.value(0),
      ]);
    final runtime = TiRtcRuntime(adapter, consoleLogEnabled: false);

    await expectLater(
      runtime.ensureInitialized(appId: 'app-1'),
      throwsA(
        isA<RtcException>()
            .having((error) => error.stage, 'stage', 'initialize')
            .having((error) => error.code, 'code', 1201),
      ),
    );
    await runtime.ensureInitialized(appId: 'app-1');

    expect(adapter.callCount, 2);
  });

  test('rejects a different configuration after initialization', () async {
    final adapter = _FakeRuntimeAdapter()..results.add(Future<int>.value(0));
    final runtime = TiRtcRuntime(adapter, consoleLogEnabled: false);
    await runtime.ensureInitialized(appId: 'app-1');

    await expectLater(
      runtime.ensureInitialized(appId: 'app-2'),
      throwsA(isA<RtcException>()),
    );
    expect(adapter.callCount, 1);
  });

  test('trims the app ID before initialization', () async {
    final adapter = _FakeRuntimeAdapter()..results.add(Future<int>.value(0));
    final runtime = TiRtcRuntime(adapter, consoleLogEnabled: false);

    await runtime.ensureInitialized(appId: ' app-1 ');
    await runtime.ensureInitialized(appId: 'app-1');

    expect(adapter.callCount, 1);
    expect(adapter.appIds, <String>['app-1']);
  });
}

class _FakeRuntimeAdapter implements RtcRuntimeAdapter {
  final results = <Future<int>>[];
  final appIds = <String>[];
  var callCount = 0;

  @override
  String errorToString(int code) => 'native-$code';

  @override
  Future<int> initialize({
    required String appId,
    required bool consoleLogEnabled,
  }) {
    final result = results[callCount];
    appIds.add(appId);
    callCount += 1;
    return result;
  }
}
