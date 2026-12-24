import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/auth_controllers.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

import '../../helpers/in_memory_session_store.dart';
import '../../helpers/mocks.dart';

void main() {
  late MockAuthRepository repository;
  late InMemorySessionStore store;
  late SessionController sessionController;

  setUp(() async {
    repository = MockAuthRepository();
    store = InMemorySessionStore();
    sessionController = SessionController(store);
    await sessionController.restore();
  });

  tearDown(() {
    sessionController.dispose();
  });

  test('login stores credentials and authenticates the session', () async {
    when(
      () => repository.signIn(
        account: (phone: false, value: 'user@example.com'),
        password: 'password',
        captchaToken: null,
      ),
    ).thenAnswer(
      (_) async => const SessionCredentials(token: 'jwt', userId: 'user-1'),
    );
    final controller = LoginController(repository, sessionController);

    final succeeded = await controller.submit(
      account: (phone: false, value: 'user@example.com'),
      password: 'password',
    );

    expect(succeeded, isTrue);
    expect(sessionController.state.status, SessionStatus.authenticated);
    expect((await store.read())?.token, 'jwt');
    controller.dispose();
  });

  test('login exposes a specific invalid-credentials message', () async {
    when(
      () => repository.signIn(
        account: (phone: false, value: 'user@example.com'),
        password: 'wrong',
        captchaToken: null,
      ),
    ).thenThrow(
      AppFailure.business(
        code: 4091,
        message: 'invalid credentials',
        serviceKind: ServiceKind.user,
        httpStatus: 401,
      ),
    );
    final controller = LoginController(repository, sessionController);

    final succeeded = await controller.submit(
      account: (phone: false, value: 'user@example.com'),
      password: 'wrong',
    );

    expect(succeeded, isFalse);
    expect(controller.state.errorMessage, '邮箱或密码错误');
    controller.dispose();
  });

  test('registration signs in with returned credentials', () async {
    when(
      () => repository.register(
        account: (phone: false, value: 'user@example.com'),
        password: 'password',
        registrationToken: 'grant',
      ),
    ).thenAnswer(
      (_) async => const SessionCredentials(token: 'jwt', userId: 'user-2'),
    );
    final controller = RegistrationController(repository, sessionController);

    final succeeded = await controller.submit(
      account: (phone: false, value: 'user@example.com'),
      password: 'password',
      registrationToken: 'grant',
    );

    expect(succeeded, isTrue);
    expect(sessionController.state.credentials?.userId, 'user-2');
    controller.dispose();
  });

  testWidgets('verification code send starts cooldown and blocks duplicates', (
    tester,
  ) async {
    const account = (phone: false, value: 'user@example.com');
    Future<void> sendCode() =>
        repository.sendRegistrationCode(account: account, captchaToken: null);
    when(sendCode).thenAnswer((_) async {});
    // Deadlines and periodic ticks must advance on the same clock.
    final history = VerificationHistory(now: tester.binding.clock.now);
    final controller = VerificationCodeController(
      repository,
      VerificationCodePurpose.registration,
      cooldownSeconds: 2,
      history: history,
    );
    try {
      expect(await controller.send(account: account), isTrue);
      expect(await controller.send(account: account), isFalse);
      expect(controller.state.secondsRemaining, 2);
      verify(sendCode).called(1);

      await tester.pump(const Duration(seconds: 1));
      expect(controller.state.secondsRemaining, 1);
      expect(await controller.send(account: account), isFalse);
      verifyNever(sendCode);

      await tester.pump(const Duration(seconds: 1));
      expect(controller.state.secondsRemaining, 0);
      expect(await controller.send(account: account), isTrue);
      expect(controller.state.secondsRemaining, 2);
      verify(sendCode).called(1);
    } finally {
      controller.dispose();
      history.dispose();
    }
  });

  test('password reset clears an existing session', () async {
    await sessionController.completeSignIn(
      const SessionCredentials(token: 'old-jwt', userId: 'user-1'),
    );
    when(
      () => repository.resetPassword(
        account: (phone: false, value: 'user@example.com'),
        password: 'new-password',
        code: '654321',
      ),
    ).thenAnswer((_) async {});
    final controller = PasswordResetController(repository, sessionController);

    final succeeded = await controller.submit(
      account: (phone: false, value: 'user@example.com'),
      password: 'new-password',
      code: '654321',
    );

    expect(succeeded, isTrue);
    expect(sessionController.state.status, SessionStatus.unauthenticated);
    expect(await store.read(), isNull);
    controller.dispose();
  });

  test(
    'limits are scoped and expire by deadline, network failures allow retry',
    () async {
      var now = DateTime.utc(2026);
      final history = VerificationHistory(now: () => now);
      addTearDown(history.dispose);
      final c = VerificationCodeController(
        repository,
        VerificationCodePurpose.registration,
        history: history,
      );
      addTearDown(c.dispose);
      final account = authAccount(phone: false, input: ' User@Example.org ');
      expect(account.value, 'user@example.org');
      final gate = Completer<void>();
      var calls = 0;
      when(() => repository.sendRegistrationCode(account: account)).thenAnswer((
        _,
      ) async {
        if (++calls == 1) {
          await gate.future;
          throw const AppFailure(kind: FailureKind.network, message: 'offline');
        }
        if (calls == 2) {
          throw AppFailure.business(
            code: 429,
            message: 'limited',
            serviceKind: ServiceKind.user,
          );
        }
      });
      final pending = c.send(account: account);
      expect(await c.send(account: account), isFalse);
      gate.complete();
      expect(await pending, isFalse);
      expect(c.blocked, isFalse);
      expect(await c.send(account: account), isFalse);
      expect(c.wasSentTo(account), isFalse);
      expect(c.state.secondsRemaining, 60);
      expect(await c.send(account: account), isFalse);
      c.select((phone: false, value: 'other@example.org'));
      expect(c.blocked, isFalse);
      now = now.add(const Duration(seconds: 44));
      c.select(authAccount(phone: false, input: 'user@example.org'));
      expect(c.state.secondsRemaining, 16);
      expect(c.state.errorMessage, contains('频繁'));
      now = now.add(const Duration(seconds: 20));
      c.refresh();
      expect(c.blocked, isFalse);
      expect(await c.send(account: account), isTrue);
      expect(c.wasSentTo(account), isTrue);
      now = now.add(const Duration(minutes: 16));
      expect(c.wasSentTo(account), isFalse);
      expect(calls, 3);
    },
  );
}
