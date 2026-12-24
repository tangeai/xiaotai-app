import 'package:thingconnect/core/storage/session_store.dart';

class InMemorySessionStore implements SessionStore {
  InMemorySessionStore({SessionCredentials? credentials, this.returning = true})
    : _credentials = credentials;

  SessionCredentials? _credentials;
  bool returning;
  @override
  Future<bool> hasSignedIn() async => returning;
  int clearCount = 0;

  @override
  Future<void> clear() async {
    clearCount += 1;
    _credentials = null;
  }

  @override
  Future<SessionCredentials?> read() async => _credentials;

  @override
  Future<void> write(SessionCredentials credentials) async {
    returning = true;
    _credentials = credentials;
  }
}
