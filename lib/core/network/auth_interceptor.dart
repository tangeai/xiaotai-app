import 'dart:async';

import 'package:dio/dio.dart';
import 'package:thingconnect/core/storage/session_store.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required SessionStore sessionStore,
    required Future<void> Function() onUnauthorized,
  }) : _sessionStore = sessionStore,
       _onUnauthorized = onUnauthorized;

  final SessionStore _sessionStore;
  final Future<void> Function() _onUnauthorized;
  String? _notifiedAuthorization;

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final credentials = await _sessionStore.read();
      if (credentials != null) {
        options.headers['Authorization'] = 'Bearer ${credentials.token}';
      }
      handler.next(options);
    } on Object catch (error, stackTrace) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          stackTrace: stackTrace,
        ),
      );
    }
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
    final authorization = options.headers['Authorization']?.toString();
    if (authorization == null || authorization.isEmpty) {
      return;
    }
    if (_notifiedAuthorization != authorization) {
      _notifiedAuthorization = authorization;
      unawaited(_onUnauthorized());
    }
  }
}
