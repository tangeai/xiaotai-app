import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/auth_models.dart';

abstract interface class AuthRepository {
  Future<AuthAccount> currentAccount();
  Future<CaptchaConfig> getCaptchaConfig();

  Future<SessionCredentials> signIn({
    required AuthAccount account,
    required String password,
    CaptchaToken? captchaToken,
  });

  Future<void> sendRegistrationCode({
    required AuthAccount account,
    CaptchaToken? captchaToken,
  });

  Future<String> verifyRegistration(AuthAccount account, String code);
  Future<SessionCredentials> register({
    required AuthAccount account,
    required String password,
    required String registrationToken,
  });

  Future<void> sendPasswordResetCode({
    required AuthAccount account,
    CaptchaToken? captchaToken,
  });

  Future<void> resetPassword({
    required AuthAccount account,
    required String password,
    required String code,
  });
}

class ApiAuthRepository implements AuthRepository {
  const ApiAuthRepository(this._apiClient, {this.language});
  final String? language;
  Map<String, String> _headers(
    AuthAccount account, {
    bool registering = false,
  }) {
    final lang = language ?? PlatformDispatcher.instance.locale.languageCode;
    if (account.phone &&
        registering &&
        lang.split('-').first.toLowerCase() == 'en') {
      throw const FormatException('Email required');
    }
    if (!account.phone && AccountValidation.email(account.value) != null) {
      throw const FormatException('Invalid email');
    }
    return {'Accept-Language': lang};
  }

  final ApiClient _apiClient;

  @override
  Future<AuthAccount> currentAccount() async {
    final result = await _apiClient.get<AuthAccount>(
      '/v1/user/me',
      serviceKind: ServiceKind.user,
      decode: (json) {
        if (json is! Map) throw const FormatException('Missing account');
        final email = (json['email'] as String?)?.trim() ?? '';
        final phone = (json['phone'] as String?)?.trim() ?? '';
        if (email.isEmpty && phone.isEmpty) {
          throw const FormatException('Missing account');
        }
        return authAccount(
          phone: email.isEmpty,
          input: email.isEmpty ? phone : email,
        );
      },
    );
    return result.data;
  }

  @override
  Future<CaptchaConfig> getCaptchaConfig() async {
    final response = await _apiClient.get<CaptchaConfig>(
      '/v1/config/captcha',
      serviceKind: ServiceKind.user,
      decode: CaptchaConfig.fromJson,
    );
    return response.data;
  }

  @override
  Future<SessionCredentials> signIn({
    required AuthAccount account,
    required String password,
    CaptchaToken? captchaToken,
  }) async {
    final response = await _apiClient.post<SessionCredentials>(
      '${account.base}/login',
      headers: _headers(account),
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        ...account.identity,
        'password': password,
        ...?_captchaData(account, captchaToken),
      },
      decode: _decodeCredentials,
    );
    return response.data;
  }

  @override
  Future<void> sendRegistrationCode({
    required AuthAccount account,
    CaptchaToken? captchaToken,
  }) async {
    await _apiClient.post<Object?>(
      '${account.base}/send-code',
      headers: _headers(account, registering: true),
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        ...account.identity,
        ...?_captchaData(account, captchaToken),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<String> verifyRegistration(AuthAccount account, String code) async {
    final response = await _apiClient.post<String>(
      '${account.base}/register/verify-code',
      headers: _headers(account, registering: true),
      serviceKind: ServiceKind.user,
      data: {...account.identity, 'code': code},
      decode: (json) {
        final token = json is Map ? json['registration_token'] : null;
        if (token is! String || token.trim().isEmpty) {
          throw const FormatException('Missing registration grant');
        }
        return token;
      },
    );
    return response.data;
  }

  @override
  Future<SessionCredentials> register({
    required AuthAccount account,
    required String password,
    required String registrationToken,
  }) async {
    final response = await _apiClient.post<SessionCredentials>(
      '${account.base}/register',
      headers: _headers(account, registering: true),
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        ...account.identity,
        'password': password,
        'registration_token': registrationToken,
      },
      decode: _decodeCredentials,
    );
    return response.data;
  }

  @override
  Future<void> sendPasswordResetCode({
    required AuthAccount account,
    CaptchaToken? captchaToken,
  }) async {
    await _apiClient.post<Object?>(
      '${account.base}/password-reset/send-code',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        ...account.identity,
        ...?_captchaData(account, captchaToken),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<void> resetPassword({
    required AuthAccount account,
    required String password,
    required String code,
  }) async {
    await _apiClient.post<Object?>(
      '${account.base}/password-reset',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        ...account.identity,
        'password': password,
        'code': code,
      },
      decode: (json) => json,
    );
  }

  static Map<String, Object?>? _captchaData(
    AuthAccount account,
    CaptchaToken? token,
  ) {
    if (account.phone) {
      // PhoneAuth.verifyHuman requires a Web or mini-program Yidun proof.
      if (token == null || token.captchaId.isEmpty || token.validate.isEmpty) {
        throw AppFailure.business(
          code: 503,
          message: '手机验证服务暂不可用，请稍后重试',
          serviceKind: ServiceKind.user,
        );
      }

      return {
        'captcha': {
          'provider': 'yidun',
          'token': token.validate,
          'metadata': {'captcha_id': token.captchaId, 'user': token.user},
        },
      };
    }
    return token?.toJson();
  }

  static SessionCredentials _decodeCredentials(Object? json) {
    if (json is! Map) {
      throw const FormatException('Credentials must be an object');
    }
    final token = json['token']?.toString() ?? '';
    final userId = json['user_id']?.toString() ?? '';
    if (token.isEmpty || userId.isEmpty) {
      throw const FormatException('Credentials are incomplete');
    }
    return SessionCredentials(token: token, userId: userId);
  }
}

abstract final class AuthErrorMessages {
  static String from(Object error, {bool phone = false}) {
    if (error is! AppFailure) {
      return '操作失败，请稍后重试';
    }
    return switch (error.businessCode) {
      4092 => '该账号尚未注册，请先注册',
      40014 => '请输入正确的中国大陆手机号',
      40015 => '请使用邮箱注册',
      4091 => phone ? '手机号或密码错误' : '邮箱或密码错误',
      40012 => '人机验证失败，请重试',
      40013 => '验证码错误或已过期',
      4090 => phone ? '该手机号已注册，请直接登录或找回密码' : '该邮箱已注册，请直接登录',
      429 => '操作过于频繁，请稍后重试',
      40000 => '输入内容有误，请检查后重试',
      50000 => '服务暂时不可用，请稍后重试',
      _ => error.message,
    };
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return ApiAuthRepository(ref.watch(apiClientProvider));
});

final captchaConfigProvider = FutureProvider<CaptchaConfig>((ref) {
  return ref.watch(authRepositoryProvider).getCaptchaConfig();
});

final currentAccountProvider = FutureProvider.autoDispose<AuthAccount>(
  (ref) => ref.watch(authRepositoryProvider).currentAccount(),
);
