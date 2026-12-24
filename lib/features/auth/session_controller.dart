import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/logging/app_logger.dart';
import 'package:thingconnect/core/storage/session_store.dart';

enum SessionStatus { unknown, authenticated, unauthenticated }

class SessionState {
  const SessionState._({required this.status, this.credentials});

  const SessionState.unknown() : this._(status: SessionStatus.unknown);

  const SessionState.authenticated(SessionCredentials credentials)
    : this._(status: SessionStatus.authenticated, credentials: credentials);

  const SessionState.unauthenticated()
    : this._(status: SessionStatus.unauthenticated);

  final SessionStatus status;
  final SessionCredentials? credentials;
}

class SessionController extends StateNotifier<SessionState> {
  SessionController(this._store) : super(const SessionState.unknown()) {
    unawaited(restore());
  }

  final SessionStore _store;
  Future<void>? _endingSession;

  Future<void> restore() async {
    try {
      final credentials = await _store.read();
      if (!mounted) {
        return;
      }
      state = credentials == null
          ? const SessionState.unauthenticated()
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
  }

  Future<void> completeSignIn(SessionCredentials credentials) async {
    await _store.clear();
    await _store.write(credentials);
    if (mounted) {
      state = SessionState.authenticated(credentials);
    }
  }

  Future<void> handleUnauthorized() => _endSession();

  Future<void> signOut() => _endSession();

  Future<void> _endSession() {
    final pending = _endingSession;
    if (pending != null) {
      return pending;
    }
    if (state.status == SessionStatus.unauthenticated) {
      return Future<void>.value();
    }

    final operation = _clearSession();
    _endingSession = operation;
    return operation.whenComplete(() {
      _endingSession = null;
    });
  }

  Future<void> _clearSession() async {
    await _store.clear();
    if (mounted) {
      state = const SessionState.unauthenticated();
    }
  }
}

final sessionControllerProvider =
    StateNotifierProvider<SessionController, SessionState>((ref) {
      return SessionController(ref.watch(sessionStoreProvider));
    });
