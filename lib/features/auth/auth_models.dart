class CaptchaConfig {
  const CaptchaConfig({required this.captchaId});

  final String captchaId;

  bool get isEnabled => captchaId.isNotEmpty;

  factory CaptchaConfig.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('Captcha config must be an object');
    }
    return CaptchaConfig(captchaId: json['captcha_id']?.toString() ?? '');
  }
}

class CaptchaToken {
  const CaptchaToken({
    required this.captchaId,
    required this.validate,
    this.user = '',
  });

  final String captchaId;
  final String validate;
  final String user;

  Map<String, String> toJson() => <String, String>{
    'captcha_id': captchaId,
    'validate': validate,
    'user': user,
  };
}

enum VerificationCodePurpose { registration, passwordReset }
