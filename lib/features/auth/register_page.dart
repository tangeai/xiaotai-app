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

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailFieldKey = GlobalKey<FormFieldState<String>>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  var _isVerifyingCode = false;
  var _agreedToLegal = true;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_isVerifyingCode) return;
    if (!_agreedToLegal) {
      AppSnackbar.showError(context, '请先同意隐私政策和用户服务协议');
      return;
    }
    final validationError = AuthValidators.email(_emailController.text);
    if (validationError != null) {
      AppSnackbar.showError(context, validationError);
      return;
    }
    final configState = ref.read(captchaConfigProvider);
    if (!configState.hasValue) {
      return;
    }
    FocusScope.of(context).unfocus();

    final email = _emailController.text;
    CaptchaToken? captchaToken;
    final config = configState.requireValue;
    if (config.isEnabled) {
      setState(() => _isVerifyingCode = true);
      try {
        captchaToken = await ref
            .read(captchaGatewayProvider)
            .verify(context, captchaId: config.captchaId);
      } finally {
        if (mounted) {
          setState(() => _isVerifyingCode = false);
        }
      }
      if (!mounted ||
          captchaToken == null ||
          email != _emailController.text ||
          !_agreedToLegal) {
        return;
      }
    }

    await ref
        .read(
          verificationCodeControllerProvider(
            VerificationCodePurpose.registration,
          ).notifier,
        )
        .send(email: _emailController.text, captchaToken: captchaToken);
  }

  Future<void> _submit() async {
    if (!_agreedToLegal) {
      AppSnackbar.showError(context, '请先同意隐私政策和用户服务协议');
      return;
    }
    final validationError =
        AuthValidators.email(_emailController.text) ??
        AuthValidators.verificationCode(_codeController.text) ??
        AuthValidators.newPassword(_passwordController.text) ??
        _confirmPasswordValidator(_confirmPasswordController.text);
    if (validationError != null) {
      AppSnackbar.showError(context, validationError);
      return;
    }
    FocusScope.of(context).unfocus();
    await ref
        .read(registrationControllerProvider.notifier)
        .submit(
          email: _emailController.text,
          password: _passwordController.text,
          code: _codeController.text,
        );
  }

  String? _confirmPasswordValidator(String? value) {
    if (value == null || value.isEmpty) {
      return '请再次输入密码';
    }
    if (value != _passwordController.text) {
      return '两次输入的密码不一致';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(registrationControllerProvider);
    final codeState = ref.watch(
      verificationCodeControllerProvider(VerificationCodePurpose.registration),
    );
    final captchaConfig = ref.watch(captchaConfigProvider);
    final isCodeBusy = codeState.isSending || _isVerifyingCode;
    final isBusy = action.isLoading || isCodeBusy;
    final errorMessage = action.errorMessage ?? codeState.errorMessage;

    return AuthShell(
      title: '创建账号',
      subtitle: '开始连接和管理设备',
      footerAction: TextButton(
        onPressed: isBusy ? null : () => context.go('/auth/login'),
        child: const Text('返回登录'),
      ),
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
              TextFormField(
                key: _emailFieldKey,
                controller: _emailController,
                autovalidateMode: AutovalidateMode.disabled,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.newUsername],
                validator: AuthValidators.email,
                decoration: const InputDecoration(
                  labelText: '邮箱',
                  hintText: '请输入邮箱地址',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              VerificationCodeField(
                controller: _codeController,
                isSending: isCodeBusy,
                secondsRemaining: codeState.secondsRemaining,
                onSend:
                    captchaConfig.hasValue &&
                        !isBusy &&
                        _agreedToLegal &&
                        !codeState.isCoolingDown
                    ? _sendCode
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              AuthPasswordField(
                controller: _passwordController,
                label: '密码',
                hint: '至少 6 位',
                validator: AuthValidators.newPassword,
                autofillHints: const <String>[AutofillHints.newPassword],
              ),
              const SizedBox(height: AppSpacing.md),
              AuthPasswordField(
                controller: _confirmPasswordController,
                label: '确认密码',
                hint: '请再次输入密码',
                validator: _confirmPasswordValidator,
                autofillHints: const <String>[AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
              ),
              if (errorMessage case final message?) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                AuthInlineMessage(message: message),
              ] else if (codeState.isCoolingDown) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                const AuthInlineMessage(
                  message: '验证码已发送，请查收邮件',
                  isSuccess: true,
                ),
              ],
              AuthAgreementConsent(
                value: _agreedToLegal,
                onChanged: (value) => setState(() => _agreedToLegal = value),
              ),
              const SizedBox(height: AppSpacing.lg),
              AuthSubmitButton(
                label: '创建账号',
                loadingLabel: '注册中...',
                isLoading: action.isLoading,
                onPressed: isCodeBusy || !_agreedToLegal ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
