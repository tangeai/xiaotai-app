import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/rtc/rtc_cleanup.dart';

void main() {
  group('TiRtcInUseRetryPolicy', () {
    const policy = TiRtcInUseRetryPolicy(
      inUseCode: 6026,
      maxAttempts: 4,
      retryDelay: Duration(milliseconds: 20),
    );

    test('retries a transient in-use result and returns success', () async {
      var attempts = 0;
      final delays = <Duration>[];

      final result = await policy.run(
        () => ++attempts < 4 ? 6026 : 0,
        delay: (duration) async => delays.add(duration),
      );

      expect(result, 0);
      expect(attempts, 4);
      expect(delays, const <Duration>[
        Duration(milliseconds: 20),
        Duration(milliseconds: 20),
        Duration(milliseconds: 20),
      ]);
    });

    test('returns the final in-use result at the retry bound', () async {
      var attempts = 0;

      final result = await policy.run(() {
        attempts++;
        return 6026;
      }, delay: (_) async {});

      expect(result, 6026);
      expect(attempts, 4);
    });

    test('does not retry an unclassified nonzero result', () async {
      var attempts = 0;

      final result = await policy.run(() {
        attempts++;
        return 6100;
      }, delay: (_) async {});

      expect(result, 6100);
      expect(attempts, 1);
    });
  });

  group('TiRtcDisposeCoordinator', () {
    test('joins concurrent disposal and releases the owner once', () async {
      final coordinator = TiRtcDisposeCoordinator();
      final release = Completer<void>();
      var calls = 0;

      final first = coordinator.run(() {
        calls++;
        return release.future;
      });
      final second = coordinator.run(() {
        calls++;
        return Future<void>.value();
      });

      expect(identical(first, second), isTrue);
      expect(coordinator.inProgress, isTrue);
      expect(calls, 1);

      release.complete();
      await Future.wait(<Future<void>>[first, second]);
      expect(coordinator.completed, isTrue);

      await coordinator.run(() {
        calls++;
        return Future<void>.value();
      });
      expect(calls, 1);
    });

    test('a later session owns an independent disposal', () async {
      final firstSession = TiRtcDisposeCoordinator();
      final secondSession = TiRtcDisposeCoordinator();
      var calls = 0;

      await firstSession.run(() async => calls++);
      await secondSession.run(() async => calls++);

      expect(calls, 2);
      expect(firstSession.completed, isTrue);
      expect(secondSession.completed, isTrue);
    });
  });

  test(
    'callback generation rejects stopped and disposed session callbacks',
    () {
      final generation = TiRtcCallbackGeneration();

      final firstSession = generation.advance();
      expect(generation.accepts(firstSession), isTrue);

      generation.invalidate();
      expect(generation.accepts(firstSession), isFalse);

      final restartedSession = generation.advance();
      expect(generation.accepts(restartedSession), isTrue);

      generation.close();
      expect(generation.accepts(restartedSession), isFalse);
      expect(generation.advance, throwsStateError);
    },
  );
}
