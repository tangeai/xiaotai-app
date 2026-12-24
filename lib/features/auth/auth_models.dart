class CaptchaConfig {
  const CaptchaConfig({required this.captchaId});

  final String captchaId;

  bool get isEnabled => captchaId.isNotEmpty;

  factory CaptchaConfig.fromJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('Captcha config must be an object');
    }
    final enabled = json['enabled'];
    if (enabled == false) return const CaptchaConfig(captchaId: '');
    final provider = json['provider'];
    if ((enabled != null && enabled is! bool) ||
        (provider != null && provider != 'yidun')) {
      throw const FormatException('Unsupported captcha configuration');
    }
    final config = json['public_config'];
    final webId = config is Map ? config['captcha_id'] : null;
    final id = webId is String && webId.trim().isNotEmpty
        ? webId
        : json['captcha_id'];
    // Legacy responses used an empty top-level ID to disable verification.
    if (id is! String || (id.trim().isEmpty && enabled != null)) {
      throw const FormatException('Missing Web captcha ID');
    }
    return CaptchaConfig(captchaId: id.trim());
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
