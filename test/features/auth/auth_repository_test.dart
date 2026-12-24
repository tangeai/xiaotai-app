import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';

import '../../helpers/stub_http_client_adapter.dart';

void main() {
  group('account transport', () {
    final requests = <RequestOptions>[];
    late ApiClient client;
    late ApiAuthRepository repository;
    setUp(() {
      requests.clear();
      client = ApiClient(
        Dio(BaseOptions(baseUrl: 'https://example.invalid'))
          ..httpClientAdapter = StubHttpClientAdapter((options) {
            requests.add(options);
            return (
              statusCode: 200,
              body: <String, Object?>{
                'code': 200,
                'msg': 'ok',
                'data': {
                  if (options.path == '/v1/user/me') 'phone': '+8613800138000',
                  'registration_token': 'grant',
                  'token': 'session',
                  'user_id': 42,
                },
              },
            );
          }),
      );
      repository = ApiAuthRepository(client, language: 'zh');
    });
    test('loads current account with no supplied user id', () async {
      expect(await repository.currentAccount(), (
        phone: true,
        value: '+8613800138000',
      ));
      expect(requests.single.path, '/v1/user/me');
      expect(requests.single.method, 'GET');
      expect(requests.single.queryParameters, isEmpty);
    });
    const proof = CaptchaToken(captchaId: 'web', validate: 'proof');
    const mobile = (phone: true, value: '13800138000');
    const email = (phone: false, value: 'test@example.com');
    for (final account in [mobile, email]) {
      test(
        'send, verify, register and login for phone=${account.phone}',
        () async {
          await repository.sendRegistrationCode(
            account: account,
            captchaToken: proof,
          );
          final grant = await repository.verifyRegistration(account, '012345');
          final result = await repository.register(
            account: account,
            registrationToken: grant,
            password: 'abcdef',
          );
          expect(result.token, 'session');
          await repository.signIn(
            account: account,
            password: 'abcdef',
            captchaToken: proof,
          );
          final base = account.phone ? '/v1/user/phone' : '/v1/user';
          final identity = account.phone
              ? {'phone': '+8613800138000'}
              : {'email': 'test@example.com'};
          final captcha = account.phone
              ? {
                  'captcha': {
                    'provider': 'yidun',
                    'token': 'proof',
                    'metadata': {'captcha_id': 'web', 'user': ''},
                  },
                }
              : proof.toJson();
          expect(requests.map((r) => r.path), [
            '$base/send-code',
            '$base/register/verify-code',
            '$base/register',
            '$base/login',
          ]);
          expect(requests.map((r) => r.data), [
            {...identity, ...captcha},
            {...identity, 'code': '012345'},
            {...identity, 'registration_token': 'grant', 'password': 'abcdef'},
            {...identity, 'password': 'abcdef', ...captcha},
          ]);
          expect(
            requests.every((r) => r.headers['Accept-Language'] == 'zh'),
            isTrue,
          );
        },
      );
    }

    Future<void> blocked(AuthAccount account) async {
      await expectLater(
        repository.sendRegistrationCode(account: account),
        throwsFormatException,
      );
      await expectLater(
        repository.verifyRegistration(account, '123456'),
        throwsFormatException,
      );
      await expectLater(
        repository.register(
          account: account,
          password: 'abcdef',
          registrationToken: 'grant',
        ),
        throwsFormatException,
      );
      expect(requests, isEmpty);
    }

    test('foreign or malformed phones never issue requests', () async {
      expect(mainlandPhone(' +8613800138000 '), '+8613800138000');
      expect(mainlandPhone('19912345678'), '+8619912345678');
      for (final input in [
        '',
        '12345678901',
        '1380013800',
        '138001380000',
        '8613800138000',
        '008613800138000',
        '+113800138000',
        '+85213800138000',
        '+88613800138000',
        '+86113800138000',
        '+86+113800138000',
        '+86+8613800138000',
        '+86 13800138000',
        'abc13800138000',
        '１３８００１３８０００',
        '13800138000x',
      ]) {
        final account = (phone: true, value: input);
        await blocked(account);
        await expectLater(
          repository.signIn(account: account, password: 'abcdef'),
          throwsFormatException,
        );
        expect(requests, isEmpty);
      }
    });
    test('phone send and login require an enabled captcha service', () async {
      await expectLater(
        repository.sendRegistrationCode(account: mobile),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        repository.signIn(account: mobile, password: 'abcdef'),
        throwsA(isA<AppFailure>()),
      );
      expect(requests, isEmpty);
    });

    test('English restricts registration only', () async {
      repository = ApiAuthRepository(client, language: 'en');
      await blocked(mobile);
      await repository.signIn(
        account: mobile,
        password: 'abcdef',
        captchaToken: proof,
      );
      await repository.sendRegistrationCode(account: email);
      expect(requests.map((r) => r.path), [
        '/v1/user/phone/login',
        '/v1/user/send-code',
      ]);
    });
  });

  test('uses Web ID and respects explicit disablement', () {
    final config = {
      'enabled': true,
      'provider': 'yidun',
      'public_config': {'captcha_id': 'web', 'mini_program_captcha_id': 'mini'},
      'captcha_id': 'legacy',
    };
    expect(CaptchaConfig.fromJson(config).captchaId, 'web');
    expect(
      CaptchaConfig.fromJson({...config, 'enabled': false}).isEnabled,
      isFalse,
    );
    expect(CaptchaConfig.fromJson({'captcha_id': ''}).isEnabled, isFalse);
  });

  test('invalid enabled configuration never disables verification', () {
    for (final config in [
      {'enabled': true, 'captcha_id': '  '},
      {
        'enabled': true,
        'public_config': {'mini_program_captcha_id': 'mini'},
      },
      {'enabled': true, 'provider': 'other', 'captcha_id': 'other'},
      {'enabled': 'false', 'captcha_id': ''},
    ]) {
      expect(() => CaptchaConfig.fromJson(config), throwsFormatException);
    }
  });

  test('loads captcha config and decodes login credentials', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter((options) {
        requests.add(options);
        if (options.path == '/v1/config/captcha') {
          return (
            statusCode: 200,
            body: <String, Object?>{
              'code': 200,
              'msg': 'ok',
              'data': <String, Object?>{'captcha_id': 'captcha-1'},
            },
          );
        }
        return (
          statusCode: 200,
          body: <String, Object?>{
            'code': 200,
            'msg': 'ok',
            'data': <String, Object?>{'token': 'jwt', 'user_id': 42},
          },
        );
      });
    final repository = ApiAuthRepository(ApiClient(dio));

    final config = await repository.getCaptchaConfig();
    final credentials = await repository.signIn(
      account: (phone: false, value: ' user@example.com '),
      password: 'password',
      captchaToken: const CaptchaToken(
        captchaId: 'captcha-1',
        validate: 'ticket',
      ),
    );

    expect(config.captchaId, 'captcha-1');
    expect(credentials.token, 'jwt');
    expect(credentials.userId, '42');
    final loginData = Map<String, Object?>.from(
      requests.last.data! as Map<dynamic, dynamic>,
    );
    expect(loginData, <String, Object?>{
      'email': 'user@example.com',
      'password': 'password',
      'captcha_id': 'captcha-1',
      'validate': 'ticket',
      'user': '',
    });
  });

  test('preserves a non-2xx login business code', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
      ..httpClientAdapter = StubHttpClientAdapter(
        (options) => (
          statusCode: 401,
          body: <String, Object?>{
            'code': 4091,
            'msg': 'invalid credentials',
            'data': null,
          },
        ),
      );
    final repository = ApiAuthRepository(ApiClient(dio));

    expect(
      repository.signIn(
        account: (phone: false, value: 'user@example.com'),
        password: 'wrong',
      ),
      throwsA(
        isA<AppFailure>()
            .having((failure) => failure.businessCode, 'businessCode', 4091)
            .having((failure) => failure.httpStatus, 'httpStatus', 401),
      ),
    );
  });

  test(
    'uses separate endpoints for registration and password reset codes',
    () async {
      final paths = <String>[];
      final proofs = <Object?>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'))
        ..httpClientAdapter = StubHttpClientAdapter((options) {
          paths.add(options.path);
          final body = options.data as Map;
          expect(body['captcha_id'], 'web');
          proofs.add(body['validate']);
          return (
            statusCode: 200,
            body: <String, Object?>{'code': 200, 'msg': 'ok', 'data': null},
          );
        });
      final repository = ApiAuthRepository(ApiClient(dio));

      await repository.sendRegistrationCode(
        account: (phone: false, value: 'user@example.com'),
        captchaToken: const CaptchaToken(
          captchaId: 'web',
          validate: 'register',
        ),
      );
      await repository.sendPasswordResetCode(
        account: (phone: false, value: 'user@example.com'),
        captchaToken: const CaptchaToken(captchaId: 'web', validate: 'reset'),
      );
      expect(proofs, ['register', 'reset']);

      expect(paths, <String>[
        '/v1/user/send-code',
        '/v1/user/password-reset/send-code',
      ]);
    },
  );

  test('maps account business errors to actionable messages', () {
    AppFailure failure(int code) => AppFailure.business(
      code: code,
      message: 'server message',
      serviceKind: ServiceKind.user,
    );

    expect(AuthErrorMessages.from(failure(4091)), '邮箱或密码错误');
    expect(AuthErrorMessages.from(failure(40012)), '人机验证失败，请重试');
    expect(AuthErrorMessages.from(failure(40013)), '验证码错误或已过期');
    expect(AuthErrorMessages.from(failure(4090)), '该邮箱已注册，请直接登录');
    expect(
      AuthErrorMessages.from(failure(4090), phone: true),
      '该手机号已注册，请直接登录或找回密码',
    );
  });
}
