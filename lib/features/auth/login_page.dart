import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_snackbar.dart';
import 'package:thingconnect/features/auth/auth_controllers.dart';
import 'package:thingconnect/features/auth/auth_form_components.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/auth/auth_shell.dart';
import 'package:thingconnect/features/auth/captcha_gateway.dart';
import 'package:thingconnect/features/auth/legal_agreement.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _accountController = TextEditingController();
  final _passwordController = TextEditingController();
  var _isVerifying = false;
  var _agreedToLegal = true;

  bool _phone = false;
  AuthAccount get _account {
    final raw = _accountController.text.trim();
    return (phone: _phone, value: _phone ? mainlandPhone(raw) ?? raw : raw);
  }

  void _edited() {
    ref.invalidate(loginControllerProvider);
  }

  void _switch() {
    setState(() => _phone = !_phone);
    _accountController.clear();
    _passwordController.clear();

    _edited();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isVerifying || ref.read(loginControllerProvider).isLoading) return;
    if (!_agreedToLegal) {
      AppSnackbar.showError(context, '请先同意隐私政策和用户服务协议');
      return;
    }
    final validationError =
        AuthValidators.account(_account) ??
        AuthValidators.requiredPassword(_passwordController.text);
    if (validationError != null) {
      AppSnackbar.showError(context, validationError);
      return;
    }
    final configState = ref.read(captchaConfigProvider);
    if (!configState.hasValue) {
      return;
    }
    FocusScope.of(context).unfocus();

    final submitted = _account;
    final password = _passwordController.text;
    CaptchaToken? captchaToken;
    final config = configState.requireValue;
    if (config.isEnabled) {
      setState(() => _isVerifying = true);
      try {
        captchaToken = await ref
            .read(captchaGatewayProvider)
            .verify(context, captchaId: config.captchaId);
      } finally {
        if (mounted) {
          setState(() => _isVerifying = false);
        }
      }
      if (!mounted ||
          captchaToken == null ||
          submitted != _account ||
          password != _passwordController.text ||
          !_agreedToLegal) {
        return;
      }
    }

    await ref
        .read(loginControllerProvider.notifier)
        .submit(
          account: _account,
          password: _passwordController.text,
          captchaToken: captchaToken,
        );
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(loginControllerProvider);
    final captchaConfig = ref.watch(captchaConfigProvider);
    final isBusy = action.isLoading || _isVerifying;

    return AuthShell(
      title: '欢迎回来',
      subtitle: '管理设备并体验实时音视频能力',
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!captchaConfig.hasValue) ...<Widget>[
                CaptchaConfigStatus(
                  value: captchaConfig,
                  onRetry: () => ref.invalidate(captchaConfigProvider),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              AccountField(
                controller: _accountController,
                phone: _phone,
                busy: isBusy,
                onEdit: _edited,
                onSwitch: _switch,
              ),
              const SizedBox(height: AppSpacing.md),
              AuthPasswordField(
                controller: _passwordController,
                label: '密码',
                hint: '请输入密码',
                validator: AuthValidators.requiredPassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => unawaited(_submit()),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: isBusy
                      ? null
                      : () => context.go('/auth/reset-password'),
                  child: const Text(
                    '忘记密码',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              ),
              if (action.errorMessage case final message?) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                AuthInlineMessage(message: message),
              ],
              AuthAgreementConsent(
                value: _agreedToLegal,
                onChanged: (value) => setState(() => _agreedToLegal = value),
              ),
              const SizedBox(height: AppSpacing.md),
              AuthSubmitButton(
                label: '登录',
                loadingLabel: _isVerifying ? '验证中...' : '登录中...',
                isLoading: isBusy,
                onPressed: captchaConfig.hasValue && _agreedToLegal
                    ? _submit
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton(
                onPressed: isBusy ? null : () => context.go('/auth/register'),
                child: const Text('免费注册'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
