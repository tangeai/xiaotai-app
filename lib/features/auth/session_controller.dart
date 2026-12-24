import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/core/storage/session_store.dart';

enum SessionStatus { unknown, authenticated, unauthenticated }

class SessionState {
  const SessionState._({
    required this.status,
    this.credentials,
    this.firstVisit = false,
    this.expired = false,
  });

  const SessionState.unknown() : this._(status: SessionStatus.unknown);

  const SessionState.authenticated(SessionCredentials credentials)
    : this._(status: SessionStatus.authenticated, credentials: credentials);

  const SessionState.unauthenticated({
    bool firstVisit = false,
    bool expired = false,
  }) : this._(
         expired: expired,
         firstVisit: firstVisit,
         status: SessionStatus.unauthenticated,
       );

  final SessionStatus status;
  final bool firstVisit, expired;
  final SessionCredentials? credentials;
}

class SessionController extends StateNotifier<SessionState> {
  SessionController(this._store) : super(const SessionState.unknown()) {
    unawaited(restore());
  }

  final SessionStore _store;
  Future<void> _pending = Future.value();
  int _generation = 0;

  // Capture both values together, without reading partially written storage.
  ({int generation, String? token}) get authorization =>
      (generation: _generation, token: state.credentials?.token);

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    // Propagate failures to the caller without poisoning later operations.
    _pending = result.catchError((Object _) {});
    return result;
  }

  Future<void> restore() => _enqueue(() async {
    try {
      final credentials = await _store.read();
      final firstVisit = credentials == null && !await _store.hasSignedIn();
      if (!mounted) {
        return;
      }
      _generation++;
      state = credentials == null
          ? SessionState.unauthenticated(firstVisit: firstVisit)
          : SessionState.authenticated(credentials);
    } on Object catch (error, stackTrace) {
      AppLogger.error(
        'Failed to restore session',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        state = const SessionState.unauthenticated();
      }
    }
  });

  Future<void> completeSignIn(SessionCredentials credentials) =>
      _enqueue(() async {
        await _store.clear();
        await _store.write(credentials);
        if (mounted) {
          _generation++;
          state = SessionState.authenticated(credentials);
        }
      });

  Future<void> handleUnauthorized(int generation) => _endSession(generation);

  Future<void> signOut() => _endSession(null);

  Future<void> _endSession(int? generation) => _enqueue(() async {
    if (!mounted ||
        state.status == SessionStatus.unauthenticated ||
        (generation != null && generation != _generation)) {
      return;
    }
    await _store.clear();
    if (mounted) {
      _generation++;
      state = SessionState.unauthenticated(expired: generation != null);
    }
  });
}

final sessionControllerProvider =
    StateNotifierProvider<SessionController, SessionState>((ref) {
      return SessionController(ref.watch(sessionStoreProvider));
    });
