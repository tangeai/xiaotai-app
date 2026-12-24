import 'dart:async';

import 'package:dio/dio.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._session);

  final SessionController _session;
  static const _generationKey = 'sessionGeneration';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final auth = _session.authorization;
    if (auth.token != null) {
      options.headers['Authorization'] = 'Bearer ${auth.token}';
      options.extra[_generationKey] = auth.generation;
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<Object?> response,
    ResponseInterceptorHandler handler,
  ) {
    final data = response.data;
    final code = data is Map
        ? int.tryParse(data['code']?.toString() ?? '')
        : null;
    if (response.statusCode == 401 || code == 401) {
      _notifyUnauthorized(response.requestOptions);
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) {
      _notifyUnauthorized(err.requestOptions);
    }
    handler.next(err);
  }

  void _notifyUnauthorized(RequestOptions options) {
    final generation = options.extra[_generationKey];
    if (generation is int) {
      unawaited(_session.handleUnauthorized(generation));
    }
  }
}
