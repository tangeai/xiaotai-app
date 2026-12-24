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

typedef AuthAccount = ({bool phone, String value});

AuthAccount authAccount({required bool phone, required String input}) {
  final raw = input.trim();
  return (
    phone: phone,
    value: phone ? mainlandPhone(raw) ?? raw : raw.toLowerCase(),
  );
}

// Classification is independent of the keyboard. A numeric local part may
// become an email address as the user continues typing.
AuthAccount enteredAccount(String input) => authAccount(
  phone: RegExp(r'^[+\d][\d\s()+.-]*$').hasMatch(input.trim()),
  input: input,
);

String? mainlandPhone(String input) {
  final match = RegExp(r'^(?:\+86)?(1[3-9][0-9]{9})$').firstMatch(input.trim());
  return match == null ? null : '+86${match[1]}';
}

extension AccountIdentity on AuthAccount {
  String get masked {
    if (phone && value.length >= 11) {
      return '${value.substring(0, value.length - 8)}****${value.substring(value.length - 4)}';
    }
    final at = value.indexOf('@');
    return at > 0 ? '${value[0]}***${value.substring(at)}' : '***';
  }

  String get base => phone ? '/v1/user/phone' : '/v1/user';

  Map<String, String> get identity {
    if (!phone) return {'email': value.trim().toLowerCase()};
    final number = mainlandPhone(value);
    if (number == null) throw const FormatException('Invalid mainland phone');
    return {'phone': number};
  }
}

abstract final class AccountValidation {
  static final _emailPattern = RegExp(
    r"^[A-Za-z0-9.!#$%&'*+/=?^_\x60{|}~-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$",
  );

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) {
      return '请输入邮箱地址';
    }
    if (!_emailPattern.hasMatch(email)) {
      return '请输入正确的邮箱地址';
    }
    return null;
  }
}
