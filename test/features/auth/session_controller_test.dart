import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

import '../../helpers/in_memory_session_store.dart';

void main() {
  test('restores an authenticated session', () async {
    final store = InMemorySessionStore(
      credentials: const SessionCredentials(token: 'jwt', userId: 'user-1'),
    );
    final controller = SessionController(store);

    await controller.restore();

    expect(controller.state.status, SessionStatus.authenticated);
    expect(controller.state.credentials?.userId, 'user-1');
    controller.dispose();
  });

  test('coalesces concurrent unauthorized notifications', () async {
    final store = InMemorySessionStore();
    final controller = SessionController(store);
    await controller.completeSignIn(
      const SessionCredentials(token: 'jwt', userId: 'user-1'),
    );
    final clearCountBeforeUnauthorized = store.clearCount;

    await Future.wait<void>(<Future<void>>[
      controller.handleUnauthorized(controller.authorization.generation),
      controller.handleUnauthorized(controller.authorization.generation),
      controller.handleUnauthorized(controller.authorization.generation),
    ]);

    expect(store.clearCount, clearCountBeforeUnauthorized + 1);
    expect(controller.state.status, SessionStatus.unauthenticated);
    controller.dispose();
  });

  test(
    'queued expiry rechecks the session after a concurrent sign-in',
    () async {
      const credentials = SessionCredentials(token: 'same', userId: '1');
      final store = InMemorySessionStore(credentials: credentials);
      final controller = SessionController(store);
      addTearDown(controller.dispose);
      await controller.restore();
      final old = controller.authorization.generation;
      await Future.wait([
        controller.completeSignIn(credentials),
        controller.handleUnauthorized(old),
        controller.handleUnauthorized(old),
      ]);
      expect(await store.read(), same(credentials));
      expect(controller.state.status, SessionStatus.authenticated);
    },
  );
}
