import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/auth/auth_form_components.dart';

import 'package:thingconnect/features/auth/auth_models.dart';

void main() {
  test(
    'account classification retains mainland rules and numeric mailboxes',
    () {
      for (final input in ['13800138000', ' +8613800138000 ']) {
        expect(enteredAccount(input).identity, {'phone': '+8613800138000'});
      }
      for (final input in [
        '',
        '12800138000',
        '+12125550000',
        '8613800138000',
        '1380013800',
        '+86 13800138000',
      ]) {
        expect(
          AuthValidators.account(enteredAccount(input)),
          isNotNull,
          reason: input,
        );
      }
      expect(enteredAccount('13800138000@Example.Org').identity, {
        'email': '13800138000@example.org',
      });
    },
  );

  test('validates email, password, and six-digit verification code', () {
    expect(AuthValidators.email('invalid'), isNotNull);
    expect(AuthValidators.email('user@example.com'), isNull);

    expect(AuthValidators.newPassword('12345'), '密码至少需要 6 位');
    expect(AuthValidators.newPassword('123456'), isNull);

    expect(AuthValidators.verificationCode('12345'), isNotNull);
    expect(AuthValidators.verificationCode('123456'), isNull);
  });
}
