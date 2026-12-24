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
import 'package:thingconnect/features/auth/session_controller.dart';

class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({
    super.key,
    this.fromProfile = false,
    this.initialPhone = false,
  });
  final bool fromProfile, initialPhone;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();

  final _accountController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  var _isVerifyingCode = false;

  late bool _phone = widget.initialPhone;
  AuthAccount get _account =>
      authAccount(phone: _phone, input: _accountController.text);

  void _edited() {
    ref.invalidate(passwordResetControllerProvider);
    _codeController.clear();
    _codes.select(_account);
  }

  void _switch() {
    setState(() => _phone = !_phone);
    _accountController.clear();
    _passwordController.clear();
    _confirmPasswordController.clear();
    _edited();
  }

  VerificationCodeController get _codes => ref.read(
    verificationCodeControllerProvider(
      VerificationCodePurpose.passwordReset,
    ).notifier,
  );
  @override
  void dispose() {
    _accountController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_isVerifyingCode || _codes.blocked) return;
    final validationError = AuthValidators.account(_account);
    if (validationError != null) {
      AppSnackbar.showError(context, validationError);
      return;
    }
    final configState = ref.read(captchaConfigProvider);
    if (!configState.hasValue) {
      return;
    }
    FocusScope.of(context).unfocus();

    ref.invalidate(passwordResetControllerProvider);
    final submitted = _account;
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
      if (!mounted || captchaToken == null || submitted != _account) {
        return;
      }
    }

    final sent = await ref
        .read(
          verificationCodeControllerProvider(
            VerificationCodePurpose.passwordReset,
          ).notifier,
        )
        .send(account: _account, captchaToken: captchaToken);
    if (mounted && sent) _codeController.clear();
  }

  Future<void> _submit() async {
    final validationError =
        AuthValidators.account(_account) ??
        AuthValidators.verificationCode(_codeController.text) ??
        AuthValidators.newPassword(_passwordController.text) ??
        _confirmPasswordValidator(_confirmPasswordController.text);
    if (validationError != null) {
      AppSnackbar.showError(context, validationError);
      return;
    }
    FocusScope.of(context).unfocus();
    if (_phone && !_codes.wasSentTo(_account)) {
      AppSnackbar.showError(context, '请先获取当前账号的验证码');
      return;
    }
    final session = ref.read(sessionControllerProvider.notifier);
    final generation = session.authorization.generation;
    final succeeded = await ref
        .read(passwordResetControllerProvider.notifier)
        .submit(
          account: _account,
          password: _passwordController.text,
          code: _codeController.text,
        );
    if (succeeded && mounted) {
      AppSnackbar.showMessage(context, '密码已重置，请使用新密码登录');
      if (widget.fromProfile) {
        await session.handleUnauthorized(generation);
      } else {
        context.go('/auth/login');
      }
    }
  }

  String? _confirmPasswordValidator(String? value) {
    if (value == null || value.isEmpty) {
      return '请再次输入新密码';
    }
    if (value != _passwordController.text) {
      return '两次输入的密码不一致';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final action = ref.watch(passwordResetControllerProvider);
    final codeState = ref.watch(
      verificationCodeControllerProvider(VerificationCodePurpose.passwordReset),
    );
    final captchaConfig = ref.watch(captchaConfigProvider);
    final isCodeBusy = codeState.isSending || _isVerifyingCode;
    final isBusy = action.isLoading || isCodeBusy;
    final errorMessage = action.errorMessage ?? codeState.errorMessage;

    return AuthShell(
      screen: AuthScreen.recovery,
      busy: isBusy,
      footerAction: TextButton(
        onPressed: isBusy
            ? null
            : () => widget.fromProfile
                  ? context.pop()
                  : context.go('/auth/login'),
        child: Text(widget.fromProfile ? '返回我的' : '返回登录'),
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
              AccountField(
                controller: _accountController,
                phone: _phone,
                busy: isBusy,
                onEdit: _edited,
                onSwitch: _switch,
              ),
              const SizedBox(height: AppSpacing.md),
              VerificationCodeField(
                controller: _codeController,
                isSending: isCodeBusy,
                secondsRemaining: codeState.secondsRemaining,
                onSend:
                    captchaConfig.hasValue &&
                        !isBusy &&
                        !codeState.isCoolingDown
                    ? _sendCode
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              AuthPasswordField(
                controller: _passwordController,
                label: '新密码',
                hint: '至少 6 位',
                validator: AuthValidators.newPassword,
                autofillHints: const <String>[AutofillHints.newPassword],
              ),
              const SizedBox(height: AppSpacing.md),
              AuthPasswordField(
                controller: _confirmPasswordController,
                label: '确认新密码',
                hint: '请再次输入新密码',
                validator: _confirmPasswordValidator,
                autofillHints: const <String>[AutofillHints.newPassword],
                textInputAction: TextInputAction.done,
              ),
              if (errorMessage case final message?) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                AuthInlineMessage(message: message),
              ] else if (codeState.isCoolingDown &&
                  _codes.wasSentTo(_account)) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                AuthInlineMessage(
                  message: _phone ? '如该号码已注册，请留意短信' : '如该邮箱已注册，验证码将发送至该邮箱',
                  isSuccess: true,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              AuthSubmitButton(
                label: '重置密码',
                loadingLabel: '重置中...',
                isLoading: action.isLoading,
                onPressed: isCodeBusy ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
