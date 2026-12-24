import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionCredentials {
  const SessionCredentials({required this.token, required this.userId});

  final String token;
  final String userId;
}

abstract interface class SessionStore {
  Future<SessionCredentials?> read();

  Future<void> write(SessionCredentials credentials);

  Future<void> clear();
  Future<bool> hasSignedIn();
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _historyKey = 'has_signed_in';
  @override
  Future<bool> hasSignedIn() => _storage.containsKey(key: _historyKey);

  static const _tokenKey = 'user_jwt';
  static const _userIdKey = 'user_id';

  final FlutterSecureStorage _storage;

  @override
  Future<SessionCredentials?> read() async {
    final values = await _storage.readAll();
    final token = values[_tokenKey];
    final userId = values[_userIdKey];
    if (token == null || token.isEmpty || userId == null || userId.isEmpty) {
      if (token != null || userId != null) {
        await clear();
      }
      return null;
    }
    return SessionCredentials(token: token, userId: userId);
  }

  @override
  Future<void> write(SessionCredentials credentials) async {
    await _storage.write(key: _tokenKey, value: credentials.token);
    await _storage.write(key: _userIdKey, value: credentials.userId);
    try {
      await _storage.write(key: _historyKey, value: '1');
    } on Object {
      // Remembering the preferred tab must not invalidate a completed sign-in.
    }
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userIdKey);
  }
}

final sessionStoreProvider = Provider<SessionStore>((ref) {
  return SecureSessionStore();
});
