import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/core/logging/app_logger.dart';

void main() {
  test('redacts sensitive map values recursively', () {
    final sanitized =
        AppLogger.sanitize(<String, Object?>{
              'email': 'member@example.com',
              'password': 'secret-value',
              'nested': <String, Object?>{'user_jwt': 'token-value'},
            })
            as Map<String, Object?>;

    expect(sanitized['email'], 'member@example.com');
    expect(sanitized['password'], '[REDACTED]');
    expect(sanitized['nested'], <String, Object?>{'user_jwt': '[REDACTED]'});
  });

  test('redacts bearer and JWT values in free text', () {
    final sanitized = AppLogger.sanitize(
      'Authorization: Bearer abc.def.ghi eyJhbGciOiJIUzI1NiJ9.e30.signature',
    );

    expect(sanitized, isNot(contains('abc.def.ghi')));
    expect(sanitized, isNot(contains('eyJhbGci')));
  });

  test('redacts secrets exposed by exception toString', () {
    final sanitized = AppLogger.sanitize(StateError('password: super-secret'));

    expect(sanitized, isNot(contains('super-secret')));
    expect(sanitized, contains('[REDACTED]'));
  });

  test('redacts platform and service credential names', () {
    final sanitized = AppLogger.sanitize(<String, Object?>{
      'access_key_id': 'access-value',
      'secret_key_id': 'secret-value',
      'mqtt_password': 'mqtt-value',
      'serviceKey': 'service-value',
    });

    expect(sanitized, <String, Object?>{
      'access_key_id': '[REDACTED]',
      'secret_key_id': '[REDACTED]',
      'mqtt_password': '[REDACTED]',
      'serviceKey': '[REDACTED]',
    });
  });

  test('redacts platform credentials embedded in free text', () {
    final sanitized = AppLogger.sanitize(
      'access_key_id=access-value mqtt-password: mqtt-value',
    );

    expect(sanitized, isNot(contains('access-value')));
    expect(sanitized, isNot(contains('mqtt-value')));
  });

  test('mirrors sanitized errors to the debug console', () {
    final messages = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) {
        messages.add(message);
      }
    };
    addTearDown(() => debugPrint = originalDebugPrint);

    AppLogger.error(
      'Failed to load contacts',
      error: StateError('token: secret-value'),
    );

    expect(messages.single, contains('[XiaoTai.Chat][ERROR]'));
    expect(messages.single, contains('Failed to load contacts'));
    expect(messages.single, contains('[REDACTED]'));
    expect(messages.single, isNot(contains('secret-value')));
  });
}
