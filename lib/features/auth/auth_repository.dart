import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_client.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/core/storage/session_store.dart';
import 'package:thingconnect/features/auth/auth_models.dart';

abstract interface class AuthRepository {
  Future<CaptchaConfig> getCaptchaConfig();

  Future<SessionCredentials> signIn({
    required String email,
    required String password,
    CaptchaToken? captchaToken,
  });

  Future<void> sendRegistrationCode({
    required String email,
    CaptchaToken? captchaToken,
  });

  Future<SessionCredentials> register({
    required String email,
    required String password,
    required String code,
  });

  Future<void> sendPasswordResetCode({
    required String email,
    CaptchaToken? captchaToken,
  });

  Future<void> resetPassword({
    required String email,
    required String password,
    required String code,
  });
}

class ApiAuthRepository implements AuthRepository {
  const ApiAuthRepository(this._apiClient);

  final ApiClient _apiClient;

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
    required String email,
    required String password,
    CaptchaToken? captchaToken,
  }) async {
    final response = await _apiClient.post<SessionCredentials>(
      '/v1/user/login',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        'email': email.trim(),
        'password': password,
        ...?_captchaData(captchaToken),
      },
      decode: _decodeCredentials,
    );
    return response.data;
  }

  @override
  Future<void> sendRegistrationCode({
    required String email,
    CaptchaToken? captchaToken,
  }) async {
    await _apiClient.post<Object?>(
      '/v1/user/send-code',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        'email': email.trim(),
        ...?_captchaData(captchaToken),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<SessionCredentials> register({
    required String email,
    required String password,
    required String code,
  }) async {
    final response = await _apiClient.post<SessionCredentials>(
      '/v1/user/register',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        'email': email.trim(),
        'password': password,
        'code': code,
      },
      decode: _decodeCredentials,
    );
    return response.data;
  }

  @override
  Future<void> sendPasswordResetCode({
    required String email,
    CaptchaToken? captchaToken,
  }) async {
    await _apiClient.post<Object?>(
      '/v1/user/password-reset/send-code',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        'email': email.trim(),
        ...?_captchaData(captchaToken),
      },
      decode: (json) => json,
    );
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String password,
    required String code,
  }) async {
    await _apiClient.post<Object?>(
      '/v1/user/password-reset',
      serviceKind: ServiceKind.user,
      data: <String, Object?>{
        'email': email.trim(),
        'password': password,
        'code': code,
      },
      decode: (json) => json,
    );
  }

  static Map<String, String>? _captchaData(CaptchaToken? token) {
    if (token == null) {
      return null;
    }
    return token.toJson();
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
  static String from(Object error) {
    if (error is! AppFailure) {
      return '操作失败，请稍后重试';
    }
    return switch (error.businessCode) {
      4091 => '邮箱或密码错误',
      40012 => '人机验证失败，请重试',
      40013 => '验证码错误或已过期',
      4090 => '该邮箱已注册，请直接登录',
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
