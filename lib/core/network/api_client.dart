import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_config.dart';
import 'package:thingconnect/core/network/api_envelope.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/core/network/auth_interceptor.dart';
import 'package:thingconnect/core/network/safe_http_log_interceptor.dart';
import 'package:thingconnect/core/network/service_kind.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

class ApiClient {
  const ApiClient(this._dio);

  final Dio _dio;

  Future<ApiEnvelope<T>> get<T>(
    String path, {
    Map<String, String>? headers,
    required ServiceKind serviceKind,
    required T Function(Object? json) decode,
    Map<String, Object?>? queryParameters,
    CancelToken? cancelToken,
  }) {
    return _request<T>(
      path,
      headers: headers,
      method: 'GET',
      serviceKind: serviceKind,
      decode: decode,
      queryParameters: queryParameters,
      cancelToken: cancelToken,
    );
  }

  Future<ApiEnvelope<T>> post<T>(
    String path, {
    required ServiceKind serviceKind,
    required T Function(Object? json) decode,
    Object? data,
    String? contentType,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
    Duration? receiveTimeout,
    Map<String, String>? headers,
  }) {
    return _request<T>(
      path,
      method: 'POST',
      serviceKind: serviceKind,
      decode: decode,
      data: data,
      contentType: contentType,
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
      receiveTimeout: receiveTimeout,
      headers: headers,
    );
  }

  Future<ApiEnvelope<T>> put<T>(
    String path, {
    required ServiceKind serviceKind,
    required T Function(Object? json) decode,
    Object? data,
    String? contentType,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) {
    return _request<T>(
      path,
      method: 'PUT',
      serviceKind: serviceKind,
      decode: decode,
      data: data,
      contentType: contentType,
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
    );
  }

  Future<ApiEnvelope<T>> delete<T>(
    String path, {
    Map<String, String>? headers,
    required ServiceKind serviceKind,
    required T Function(Object? json) decode,
    Object? data,
    CancelToken? cancelToken,
  }) {
    return _request<T>(
      path,
      headers: headers,
      method: 'DELETE',
      serviceKind: serviceKind,
      decode: decode,
      data: data,
      cancelToken: cancelToken,
    );
  }

  Future<ApiEnvelope<T>> _request<T>(
    String path, {
    required String method,
    required ServiceKind serviceKind,
    required T Function(Object? json) decode,
    Map<String, Object?>? queryParameters,
    Object? data,
    String? contentType,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
    Duration? receiveTimeout,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await _dio.request<Object?>(
        path,
        data: data,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
        options: Options(
          method: method,
          contentType: contentType,
          receiveTimeout: receiveTimeout,
          headers: headers,
          // ThingConnect returns useful business envelopes for non-2xx status
          // codes. Parse them before Dio converts the response to a generic
          // transport error.
          validateStatus: (status) => status != null && status < 600,
        ),
      );
      final raw = response.data;
      if (response.statusCode == 429 && raw is! Map) {
        throw AppFailure.business(
          code: 429,
          message: '操作过于频繁，请稍后重试',
          serviceKind: serviceKind,
          httpStatus: 429,
        );
      }
      if (raw is! Map) {
        throw AppFailure(
          kind: FailureKind.parsing,
          httpStatus: response.statusCode,
          message: '服务响应格式错误',
        );
      }

      final body = Map<String, Object?>.from(raw);
      final code = _readCode(body['code']);
      final message = body['msg']?.toString() ?? '';
      final requestId =
          response.headers.value('x-request-id') ??
          body['request_id']?.toString();
      if (code != 200) {
        throw AppFailure.business(
          code: code,
          // AI messages may echo prompts, filenames, or credentials. Keep
          // code/request-id for handling without retaining private text.
          message: serviceKind == ServiceKind.ai ? 'AI 请求未成功，请稍后重试' : message,
          serviceKind: serviceKind,
          httpStatus: response.statusCode,
          requestId: requestId,
        );
      }

      return ApiEnvelope<T>(
        code: code,
        message: message,
        data: decode(body['data']),
        httpStatus: response.statusCode,
        requestId: requestId,
        serviceKind: serviceKind,
      );
    } on DioException catch (error) {
      throw AppFailure.fromDio(error, serviceKind: serviceKind);
    } on AppFailure {
      rethrow;
    } on Object catch (error) {
      throw AppFailure(
        kind: FailureKind.parsing,
        message: '服务响应格式错误',
        serviceKind: serviceKind,
        cause: error,
      );
    }
  }

  static int _readCode(Object? value) {
    if (value is int) {
      return value;
    }
    return int.tryParse(value?.toString() ?? '') ?? -1;
  }
}

final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUri.toString(),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(ref.watch(sessionControllerProvider.notifier)),
  );
  if (config.httpLogEnabled) {
    dio.interceptors.add(SafeHttpLogInterceptor());
  }
  return dio;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(dioProvider));
});
