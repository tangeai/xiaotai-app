import 'package:dio/dio.dart';
import 'package:thingconnect/core/logging/app_logger.dart';

class SafeHttpLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    AppLogger.info(
      'HTTP request',
      data: <String, Object?>{
        'method': options.method,
        'path': options.uri.path,
      },
    );
    handler.next(options);
  }

  @override
  void onResponse(
    Response<Object?> response,
    ResponseInterceptorHandler handler,
  ) {
    AppLogger.info(
      'HTTP response',
      data: <String, Object?>{
        'method': response.requestOptions.method,
        'path': response.requestOptions.uri.path,
        'status': response.statusCode,
      },
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    AppLogger.warning(
      'HTTP error',
      data: <String, Object?>{
        'method': err.requestOptions.method,
        'path': err.requestOptions.uri.path,
        'status': err.response?.statusCode,
        'type': err.type.name,
      },
    );
    handler.next(err);
  }
}
