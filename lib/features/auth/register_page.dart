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

class _RegisterPageState extends ConsumerState<RegisterPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (_english &&
        _account.phone &&
        (_sentHere ||
            _grant != null ||
            _checking ||
            _isVerifyingCode ||
            _codes.blocked)) {
      _changeAccount();
    } else {
      setState(() {});
    }
  }

  final _formKey = GlobalKey<FormState>();

  final _accountController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  var _isVerifyingCode = false;
  var _agreedToLegal = false;

  AuthAccount get _account => enteredAccount(_accountController.text);

  bool _sentHere = false;
  String? _grant;
  String? _verificationError;
  bool _checking = false;
  bool get _english =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'en';

  void _edited() {
    ref.invalidate(registrationControllerProvider);
    _codeController.clear();
    _codes.select(
      _english && _account.phone
          ? authAccount(phone: false, input: _accountController.text)
          : _account,
    );
    _sentHere = false;
    setState(() {
      _grant = null;
      _verificationError = null;
    });
  }

  VerificationCodeController get _codes => ref.read(
    verificationCodeControllerProvider(
      VerificationCodePurpose.registration,
    ).notifier,
  );
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accountController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_isVerifyingCode || _codes.blocked) return;
    if (!_agreedToLegal) {
      AppSnackbar.showError(context, '请先阅读并同意用户协议和隐私政策');
      return;
    }
    if (_english && _account.phone) {
      AppSnackbar.showError(context, '请使用邮箱注册');
      return;
    }
    final validationError = AuthValidators.account(_account);
    if (validationError != null) {
      AppSnackbar.showError(context, validationError);
      return;
    }
    setState(() => _verificationError = null);
    ref.invalidate(registrationControllerProvider);
    final configState = ref.read(captchaConfigProvider);
    if (!configState.hasValue) {
      return;
    }
    FocusScope.of(context).unfocus();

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
      if (!mounted ||
          captchaToken == null ||
          submitted != _account ||
          !_agreedToLegal) {
        return;
      }
    }

    final sent = await ref
        .read(
          verificationCodeControllerProvider(
            VerificationCodePurpose.registration,
          ).notifier,
        )
        .send(account: _account, captchaToken: captchaToken);
    if (mounted &&
        sent &&
        submitted == _account &&
        !(_account.phone && _english)) {
      _codeController.clear();
      setState(() => _sentHere = true);
    }
  }

  Future<void> _submit() async {
    if (!_agreedToLegal) {
      AppSnackbar.showError(context, '请先阅读并同意用户协议和隐私政策');
      return;
    }
    if (_checking ||
        ref.read(registrationControllerProvider).isLoading ||
        (_account.phone && _english)) {
      return;
    }
    final grant = _grant;
    if (grant == null) {
      final error =
          AuthValidators.account(_account) ??
          AuthValidators.verificationCode(_codeController.text);
      if (error != null) {
        AppSnackbar.showError(context, error);
        return;
      }
      final submitted = _account;
      if (!_codes.wasSentTo(submitted)) {
        AppSnackbar.showError(context, '请先获取当前账号的验证码');
        return;
      }
      FocusScope.of(context).unfocus();
      ref.invalidate(registrationControllerProvider);
      setState(() {
        _checking = true;
        _verificationError = null;
      });
      try {
        final token = await ref
            .read(authRepositoryProvider)
            .verifyRegistration(submitted, _codeController.text);
        if (mounted &&
            submitted == _account &&
            _agreedToLegal &&
            !(_account.phone && _english)) {
          setState(() => _grant = token);
          _codeController.clear();
        }
      } on Object catch (error) {
        if (mounted && submitted == _account) {
          setState(
            () => _verificationError = AuthErrorMessages.from(
              error,
              phone: _account.phone,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _checking = false);
      }
      return;
    }
    final validationError =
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
          account: _account,
          password: _passwordController.text,
          registrationToken: grant,
        );
    if (mounted && ref.read(registrationControllerProvider).expired) {
      _backToCode();
    }
  }

  void _changeAccount() {
    _accountController.clear();
    _passwordController.clear();
    _confirmPasswordController.clear();
    _edited();
  }

  void _backToCode() {
    _passwordController.clear();
    _confirmPasswordController.clear();
    setState(() => _grant = null);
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
    final isBusy = action.isLoading || isCodeBusy || _checking;
    // A previous send can restore its cooldown while the account is
    // still being typed. Keep the field mounted until an explicit send.
    final codeStage =
        _grant == null &&
        !(_english && _account.phone) &&
        _codes.wasSentTo(_account);
    final accountStage = _grant == null && !codeStage;
    final errorMessage =
        _verificationError ?? action.errorMessage ?? codeState.errorMessage;

    return AuthShell(
      screen: AuthScreen.register,
      busy: isBusy,
      footerAction: accountStage
          ? TextButton(
              onPressed: isBusy ? null : () => context.go('/auth/login'),
              child: const Text('已有账号？ 去登录'),
            )
          : null,
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _grant == null ? '验证账号' : '设置密码',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              if (!captchaConfig.hasValue) ...<Widget>[
                CaptchaConfigStatus(
                  value: captchaConfig,
                  onRetry: () => ref.invalidate(captchaConfigProvider),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (_grant == null) ...[
                if (codeStage && _sentHere)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(_account.masked),
                      TextButton(
                        onPressed: isBusy ? null : _changeAccount,
                        child: const Text('更换账号'),
                      ),
                    ],
                  )
                else
                  AccountField(
                    controller: _accountController,
                    busy: isBusy,
                    onEdit: _edited,
                    emailOnly: _english,
                    registration: true,
                  ),
                const SizedBox(height: AppSpacing.md),
                if (codeStage)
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
              ] else ...[
                TextButton(
                  onPressed: isBusy ? null : _changeAccount,
                  child: Text('更换账号 · ${_account.masked}'),
                ),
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
              ],
              if (errorMessage case final message?) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                AuthInlineMessage(message: message),
              ] else if (codeStage && codeState.isCoolingDown) ...<Widget>[
                const SizedBox(height: AppSpacing.md),
                AuthInlineMessage(
                  message: _account.phone ? '验证码请求已受理，请留意短信' : '验证码已发送，请查收邮件',
                  isSuccess: true,
                ),
              ],
              if (_grant == null)
                AuthAgreementConsent(
                  value: _agreedToLegal,
                  onChanged: (value) => setState(() => _agreedToLegal = value),
                ),
              const SizedBox(height: AppSpacing.lg),
              AuthSubmitButton(
                label: accountStage
                    ? '发送验证码'
                    : codeStage
                    ? '验证并继续'
                    : '注册并登录',
                loadingLabel: accountStage
                    ? '发送中…'
                    : _checking
                    ? '验码中…'
                    : '注册中…',
                isLoading: isBusy,
                onPressed:
                    accountStage &&
                        (!captchaConfig.hasValue || codeState.isCoolingDown)
                    ? null
                    : accountStage
                    ? _sendCode
                    : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
