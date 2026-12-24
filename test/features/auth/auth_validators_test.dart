import 'package:flutter_test/flutter_test.dart';
import 'package:thingconnect/features/auth/auth_form_components.dart';

void main() {
  test('validates email, password, and six-digit verification code', () {
    expect(AuthValidators.email('invalid'), isNotNull);
    expect(AuthValidators.email('user@example.com'), isNull);

    expect(AuthValidators.newPassword('12345'), '密码至少需要 6 位');
    expect(AuthValidators.newPassword('123456'), isNull);

    expect(AuthValidators.verificationCode('12345'), isNotNull);
    expect(AuthValidators.verificationCode('123456'), isNull);
  });
}
