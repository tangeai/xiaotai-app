import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

abstract final class AppLogger {
  static const _name = 'XiaoTai.Chat';
  static const _redacted = '[REDACTED]';
  static final _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9._~+/=-]+',
    caseSensitive: false,
  );
  static final _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final _secretAssignmentPattern = RegExp(
    r'(access[_-]?key(?:[_-]?id)?|authorization|captcha(?:validate)?|device[_-]?(?:secret[_-]?)?key|email[_-]?code|jwt|mqtt[_-]?(?:key|password)|password|secret(?:[_-]?key(?:[_-]?id)?)?|service[_-]?key|token|verification[_-]?code)(\s*[:=]\s*)([^,\s}\]]+)',
    caseSensitive: false,
  );
  static const _sensitiveKeys = <String>{
    'accesskey',
    'accesskeyid',
    'authorization',
    'bearer',
    'captcha',
    'captchavalidate',
    'devicekey',
    'emailcode',
    'jwt',
    'mqttkey',
    'mqttpassword',
    'password',
    'secret',
    'secretkey',
    'secretkeyid',
    'servicekey',
    'token',
    'userjwt',
    'verificationcode',
  };
  static ValueChanged<String>? _testObserver;

  @visibleForTesting
  static void setObserverForTesting(ValueChanged<String>? observer) {
    _testObserver = observer;
  }

  static void info(String message, {Object? data}) {
    final output = _message(message, data);
    _testObserver?.call(output);
    developer.log(output, name: _name, level: 800);
  }

  static void warning(String message, {Object? data}) {
    final output = _message(message, data);
    _testObserver?.call(output);
    developer.log(output, name: _name, level: 900);
  }

  static void error(
    String message, {
    Object? error,
    StackTrace? stackTrace,
    Object? data,
  }) {
    final logMessage = _message(message, data);
    _testObserver?.call(
      '$logMessage${error == null ? '' : ' error=${sanitize(error)}'}',
    );
    developer.log(
      logMessage,
      name: _name,
      level: 1000,
      error: sanitize(error),
      stackTrace: stackTrace,
    );
    if (kDebugMode) {
      final safeError = sanitize(error);
      debugPrint(
        '[$_name][ERROR] $logMessage'
        '${safeError == null ? '' : ' error=$safeError'}',
      );
    }
  }

  static Object? sanitize(Object? value, {String? key}) {
    if (key != null && _isSensitiveKey(key)) {
      return _redacted;
    }
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          entry.key.toString(): sanitize(
            entry.value,
            key: entry.key.toString(),
          ),
      };
    }
    if (value is Iterable) {
      return value.map<Object?>((item) => sanitize(item)).toList();
    }
    if (value is String) {
      return value
          .replaceAll(_bearerPattern, 'Bearer $_redacted')
          .replaceAll(_jwtPattern, _redacted)
          .replaceAllMapped(
            _secretAssignmentPattern,
            (match) => '${match.group(1)}${match.group(2)}$_redacted',
          );
    }
    if (value is num || value is bool) {
      return value;
    }
    return sanitize(value.toString());
  }

  static bool _isSensitiveKey(String key) {
    final normalized = key.replaceAll(RegExp('[^a-zA-Z]'), '').toLowerCase();
    return _sensitiveKeys.any(normalized.contains);
  }

  static String _message(String message, Object? data) {
    if (data == null) {
      return sanitize(message).toString();
    }
    return '${sanitize(message)} ${sanitize(data)}';
  }
}
