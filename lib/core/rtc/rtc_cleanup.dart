import 'dart:async';

typedef RtcCleanupDelay = Future<void> Function(Duration duration);

final class TiRtcInUseRetryPolicy {
  const TiRtcInUseRetryPolicy({
    required this.inUseCode,
    required this.maxAttempts,
    required this.retryDelay,
  }) : assert(maxAttempts > 0);

  final int inUseCode;
  final int maxAttempts;
  final Duration retryDelay;

  Future<int> run(
    int Function() operation, {
    RtcCleanupDelay delay = _defaultDelay,
  }) async {
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final code = operation();
      if (code != inUseCode || attempt == maxAttempts) {
        return code;
      }
      await delay(retryDelay);
    }
    throw StateError('Unreachable TiRTC cleanup retry state.');
  }
}

final class TiRtcDisposeCoordinator {
  Future<void>? _operation;
  var _completed = false;

  bool get inProgress => _operation != null && !_completed;

  bool get completed => _completed;

  Future<void> run(Future<void> Function() operation) {
    if (_completed) {
      return Future<void>.value();
    }
    final current = _operation;
    if (current != null) {
      return current;
    }

    late final Future<void> future;
    future = Future<void>.sync(operation)
        .then<void>((_) {
          _completed = true;
        })
        .whenComplete(() {
          if (!_completed) {
            _operation = null;
          }
        });
    _operation = future;
    return future;
  }
}

final class TiRtcCallbackGeneration {
  var _generation = 0;
  var _closed = false;

  int get current => _generation;

  int advance() {
    if (_closed) {
      throw StateError('TiRTC callback generation is closed.');
    }
    return ++_generation;
  }

  void invalidate() {
    ++_generation;
  }

  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    ++_generation;
  }

  bool accepts(int generation) => !_closed && generation == _generation;
}

Future<void> _defaultDelay(Duration duration) => Future<void>.delayed(duration);
