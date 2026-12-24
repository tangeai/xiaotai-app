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

  test(
    'verification code send starts cooldown and blocks duplicates',
    () async {
      when(
        () => repository.sendRegistrationCode(
          account: (phone: false, value: 'user@example.com'),
          captchaToken: null,
        ),
      ).thenAnswer((_) async {});
      final controller = VerificationCodeController(
        repository,
        VerificationCodePurpose.registration,
        cooldownSeconds: 2,
        tickDuration: const Duration(milliseconds: 2),
      );

      final first = await controller.send(
        account: (phone: false, value: 'user@example.com'),
      );
      final duplicate = await controller.send(
        account: (phone: false, value: 'user@example.com'),
      );

      expect(first, isTrue);
      expect(duplicate, isFalse);
      expect(controller.state.secondsRemaining, 2);
      verify(
        () => repository.sendRegistrationCode(
          account: (phone: false, value: 'user@example.com'),
          captchaToken: null,
        ),
      ).called(1);

      await Future<void>.delayed(const Duration(milliseconds: 8));
      expect(controller.state.secondsRemaining, 0);
      controller.dispose();
    },
  );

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
}
