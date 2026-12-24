import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';
import 'package:thingconnect/features/auth/auth_models.dart';

abstract final class AuthValidators {
  static String? email(String? value) => AccountValidation.email(value);

  static String? account(AuthAccount account) => account.phone
      ? (mainlandPhone(account.value) == null ? '请输入正确的中国大陆手机号' : null)
      : email(account.value);

  static String? requiredPassword(String? value) {
    if (value == null || value.isEmpty) {
      return '请输入密码';
    }
    return null;
  }

  static String? newPassword(String? value) {
    if (value == null || value.isEmpty) {
      return '请输入密码';
    }
    if (value.runes.length < 6) {
      return '密码至少需要 6 位';
    }
    if (utf8.encode(value).length > 72) {
      return '密码不能超过 72 字节';
    }
    return null;
  }

  static String? verificationCode(String? value) {
    if (value == null || value.isEmpty) {
      return '请输入验证码';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      return '请输入 6 位数字验证码';
    }
    return null;
  }
}

class AccountField extends StatelessWidget {
  const AccountField({
    super.key,
    required this.controller,
    required this.busy,
    required this.onEdit,
    this.registration = false,
    this.emailOnly = false,
    this.recovery = false,
  });
  final TextEditingController controller;
  final bool busy, registration, emailOnly, recovery;
  final VoidCallback onEdit;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    readOnly: busy,
    onChanged: (_) => onEdit(),
    autocorrect: false,
    enableSuggestions: false,
    keyboardType: TextInputType.emailAddress,
    textInputAction: TextInputAction.next,
    autofillHints: [
      registration ? AutofillHints.newUsername : AutofillHints.username,
    ],
    decoration: InputDecoration(
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: const OutlineInputBorder(),
      labelText: emailOnly ? '邮箱' : '账号',
      hintText: emailOnly
          ? '请输入邮箱地址'
          : recovery
          ? '请输入邮箱或手机号'
          : '邮箱或手机号',
    ),
  );
}

class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.validator,
    this.autofillHints = const <String>[AutofillHints.password],
    this.textInputAction = TextInputAction.next,
    this.onFieldSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final FormFieldValidator<String> validator;
  final Iterable<String> autofillHints;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  var _obscureText = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscureText,
      autovalidateMode: AutovalidateMode.disabled,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      onFieldSubmitted: widget.onFieldSubmitted,
      decoration: InputDecoration(
        floatingLabelBehavior: FloatingLabelBehavior.always,
        border: const OutlineInputBorder(),
        labelText: widget.label,
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: _obscureText ? '显示密码' : '隐藏密码',
          onPressed: () => setState(() => _obscureText = !_obscureText),
          icon: Icon(
            _obscureText
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
        ),
      ),
    );
  }
}

class VerificationCodeField extends StatelessWidget {
  const VerificationCodeField({
    required this.controller,
    required this.onSend,
    this.isSending = false,
    this.secondsRemaining = 0,
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback? onSend;
  final bool isSending;
  final int secondsRemaining;

  @override
  Widget build(BuildContext context) {
    final codeField = TextFormField(
      controller: controller,
      autovalidateMode: AutovalidateMode.disabled,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      validator: AuthValidators.verificationCode,
      decoration: const InputDecoration(
        floatingLabelBehavior: FloatingLabelBehavior.always,
        border: OutlineInputBorder(),
        labelText: '验证码',
        hintText: '6 位数字',
        counterText: '',
        prefixIcon: Icon(Icons.password_rounded),
      ),
    );
    final sendButton = OutlinedButton(
      onPressed: onSend,
      child: isSending
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(
              secondsRemaining > 0 ? '${secondsRemaining}s 后重试' : '获取验证码',
              maxLines: 1,
            ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              codeField,
              const SizedBox(height: AppSpacing.sm),
              sendButton,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: codeField),
            const SizedBox(width: AppSpacing.sm),
            SizedBox(width: 132, child: sendButton),
          ],
        );
      },
    );
  }
}

class AuthInlineMessage extends StatelessWidget {
  const AuthInlineMessage({
    required this.message,
    this.isSuccess = false,
    this.action,
    super.key,
  });

  final String message;
  final bool isSuccess;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return AppInlineNotice(
      message: message,
      tone: isSuccess ? AppStatusTone.success : AppStatusTone.danger,
      action: action,
    );
  }
}

class CaptchaConfigStatus extends StatelessWidget {
  const CaptchaConfigStatus({
    required this.value,
    required this.onRetry,
    super.key,
  });

  final AsyncValue<CaptchaConfig> value;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      data: (_) => const SizedBox.shrink(),
      loading: () => const LinearProgressIndicator(minHeight: 2),
      error: (error, stackTrace) => AuthInlineMessage(
        message: '安全验证配置加载失败，请检查网络后重试',
        action: IconButton(
          tooltip: '重新加载',
          onPressed: onRetry,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.refresh_rounded, size: 18),
        ),
      ),
    );
  }
}

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    required this.label,
    required this.loadingLabel,
    required this.isLoading,
    required this.onPressed,
    super.key,
  });

  final String label;
  final String loadingLabel;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 44),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: isLoading ? null : onPressed,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 150),
        child: isLoading
            ? Row(
                key: const ValueKey<String>('loading'),
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(loadingLabel),
                ],
              )
            : Text(label, key: const ValueKey<String>('idle')),
      ),
    );
  }
}
