import 'package:dio/dio.dart';
import 'package:thingconnect/core/network/service_kind.dart';

enum FailureKind {
  network,
  timeout,
  unauthorized,
  validation,
  forbidden,
  business,
  server,
  parsing,
  cancelled,
}

class AppFailure implements Exception {
  const AppFailure({
    required this.kind,
    required this.message,
    this.httpStatus,
    this.businessCode,
    this.serviceKind,
    this.requestId,
    this.cause,
  });

  factory AppFailure.fromDio(
    DioException exception, {
    ServiceKind? serviceKind,
  }) {
    final status = exception.response?.statusCode;
    final kind = switch (exception.type) {
      DioExceptionType.cancel => FailureKind.cancelled,
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.transformTimeout => FailureKind.timeout,
      DioExceptionType.connectionError ||
      DioExceptionType.badCertificate => FailureKind.network,
      DioExceptionType.badResponse => _kindFromStatus(status),
      DioExceptionType.unknown => FailureKind.network,
    };

    return AppFailure(
      kind: kind,
      message: _safeMessage(kind),
      httpStatus: status,
      serviceKind: serviceKind,
      requestId: exception.response?.headers.value('x-request-id'),
      // DioException retains RequestOptions, including request bodies and
      // multipart metadata. Keep only the non-sensitive failure category so
      // diagnostics cannot accidentally expose credentials or private input.
      cause: exception.type,
    );
  }

  factory AppFailure.business({
    required int code,
    required String message,
    required ServiceKind serviceKind,
    int? httpStatus,
    String? requestId,
  }) {
    return AppFailure(
      kind: code == 401 ? FailureKind.unauthorized : FailureKind.business,
      message: message.isEmpty ? '请求未成功，请稍后重试' : message,
      httpStatus: httpStatus,
      businessCode: code,
      serviceKind: serviceKind,
      requestId: requestId,
    );
  }

  final FailureKind kind;
  final String message;
  final int? httpStatus;
  final int? businessCode;
  final ServiceKind? serviceKind;
  final String? requestId;
  final Object? cause;

  static FailureKind _kindFromStatus(int? status) {
    if (status != null && status >= 500) {
      return FailureKind.server;
    }
    return switch (status) {
      400 || 422 => FailureKind.validation,
      401 => FailureKind.unauthorized,
      403 => FailureKind.forbidden,
      _ => FailureKind.business,
    };
  }

  static String _safeMessage(FailureKind kind) {
    return switch (kind) {
      FailureKind.network => '网络连接失败，请检查网络后重试',
      FailureKind.timeout => '请求超时，请稍后重试',
      FailureKind.unauthorized => '登录状态已失效，请重新登录',
      FailureKind.validation => '请求参数有误，请检查后重试',
      FailureKind.forbidden => '没有权限执行此操作',
      FailureKind.server => '服务暂时不可用，请稍后重试',
      FailureKind.cancelled => '请求已取消',
      FailureKind.business || FailureKind.parsing => '请求失败，请稍后重试',
    };
  }

  @override
  String toString() {
    return 'AppFailure(kind: $kind, httpStatus: $httpStatus, '
        'businessCode: $businessCode, serviceKind: $serviceKind, '
        'requestId: $requestId, message: $message)';
  }
}
