import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/core/network/api_failure.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

class AuthActionState {
  const AuthActionState({
    this.isLoading = false,
    this.errorMessage,
    this.expired = false,
  });
  final bool expired;

  final bool isLoading;
  final String? errorMessage;
}

class LoginController extends StateNotifier<AuthActionState> {
  LoginController(this._repository, this._sessionController)
    : super(const AuthActionState());

  final AuthRepository _repository;
  final SessionController _sessionController;

  Future<bool> submit({
    required AuthAccount account,
    required String password,
    CaptchaToken? captchaToken,
  }) async {
    if (state.isLoading) {
      return false;
    }
    state = const AuthActionState(isLoading: true);
    try {
      final credentials = await _repository.signIn(
        account: account,
        password: password,
        captchaToken: captchaToken,
      );
      await _sessionController.completeSignIn(credentials);
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = AuthActionState(
          errorMessage: AuthErrorMessages.from(error, phone: account.phone),
        );
      }
      return false;
    }
  }
}

class RegistrationController extends StateNotifier<AuthActionState> {
  RegistrationController(this._repository, this._sessionController)
    : super(const AuthActionState());

  final AuthRepository _repository;
  final SessionController _sessionController;

  Future<bool> submit({
    required AuthAccount account,
    required String password,
    required String registrationToken,
  }) async {
    if (state.isLoading) {
      return false;
    }
    state = const AuthActionState(isLoading: true);
    try {
      final credentials = await _repository.register(
        account: account,
        password: password,
        registrationToken: registrationToken,
      );
      await _sessionController.completeSignIn(credentials);
      return true;
    } on Object catch (error) {
      if (mounted) {
        final expired =
            error is AppFailure && [40013, 4090].contains(error.businessCode);
        state = AuthActionState(
          expired: expired,
          errorMessage: expired && error.businessCode == 40013
              ? '注册验证已失效，请重新获取验证码'
              : AuthErrorMessages.from(error, phone: account.phone),
        );
      }
      return false;
    }
  }
}

class PasswordResetController extends StateNotifier<AuthActionState> {
  PasswordResetController(this._repository, this._sessionController)
    : super(const AuthActionState());

  final AuthRepository _repository;
  final SessionController _sessionController;

  Future<bool> submit({
    required AuthAccount account,
    required String password,
    required String code,
  }) async {
    if (state.isLoading) {
      return false;
    }
    state = const AuthActionState(isLoading: true);
    try {
      await _repository.resetPassword(
        account: account,
        password: password,
        code: code,
      );
      await _sessionController.signOut();
      if (mounted) {
        state = const AuthActionState();
      }
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = AuthActionState(
          errorMessage: AuthErrorMessages.from(error, phone: account.phone),
        );
      }
      return false;
    }
  }
}

class VerificationCodeState {
  const VerificationCodeState({
    this.isSending = false,
    this.secondsRemaining = 0,
    this.errorMessage,
  });

  final bool isSending;
  final int secondsRemaining;
  final String? errorMessage;

  bool get isCoolingDown => secondsRemaining > 0;
}

class VerificationCodeController extends StateNotifier<VerificationCodeState> {
  VerificationCodeController(
    this._repository,
    this._purpose, {
    this.cooldownSeconds = 60,
    this.tickDuration = const Duration(seconds: 1),
  }) : super(const VerificationCodeState());

  final AuthRepository _repository;
  final VerificationCodePurpose _purpose;
  final int cooldownSeconds;
  final Duration tickDuration;
  Timer? _timer;
  bool get blocked => state.isSending || state.isCoolingDown;
  final _destinations = <AuthAccount>{};
  bool wasSentTo(AuthAccount account) => _destinations.contains(account);
  final _deadlines = <AuthAccount, DateTime>{};
  void select(AuthAccount account) {
    _timer?.cancel();
    final left =
        _deadlines[account]?.difference(DateTime.now()).inMilliseconds ?? 0;
    state = VerificationCodeState(
      secondsRemaining: left > 0
          ? (left / tickDuration.inMilliseconds).ceil()
          : 0,
    );
    if (left > 0) _startTimer();
  }

  Future<bool> send({
    required AuthAccount account,
    CaptchaToken? captchaToken,
  }) async {
    if (state.isSending || state.isCoolingDown) {
      return false;
    }
    state = const VerificationCodeState(isSending: true);
    try {
      switch (_purpose) {
        case VerificationCodePurpose.registration:
          await _repository.sendRegistrationCode(
            account: account,
            captchaToken: captchaToken,
          );
        case VerificationCodePurpose.passwordReset:
          await _repository.sendPasswordResetCode(
            account: account,
            captchaToken: captchaToken,
          );
      }
      if (!mounted) {
        return false;
      }
      _destinations.add(account);
      _deadlines[account] = DateTime.now().add(tickDuration * cooldownSeconds);
      state = VerificationCodeState(secondsRemaining: cooldownSeconds);
      _startTimer();
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = VerificationCodeState(
          errorMessage: AuthErrorMessages.from(error, phone: account.phone),
        );
      }
      return false;
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(tickDuration, (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = state.secondsRemaining - 1;
      if (next <= 0) {
        timer.cancel();
        state = const VerificationCodeState();
      } else {
        state = VerificationCodeState(secondsRemaining: next);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final loginControllerProvider =
    StateNotifierProvider.autoDispose<LoginController, AuthActionState>((ref) {
      return LoginController(
        ref.watch(authRepositoryProvider),
        ref.read(sessionControllerProvider.notifier),
      );
    });

final registrationControllerProvider =
    StateNotifierProvider.autoDispose<RegistrationController, AuthActionState>((
      ref,
    ) {
      return RegistrationController(
        ref.watch(authRepositoryProvider),
        ref.read(sessionControllerProvider.notifier),
      );
    });

final passwordResetControllerProvider =
    StateNotifierProvider.autoDispose<PasswordResetController, AuthActionState>(
      (ref) {
        return PasswordResetController(
          ref.watch(authRepositoryProvider),
          ref.read(sessionControllerProvider.notifier),
        );
      },
    );

final verificationCodeControllerProvider = StateNotifierProvider.autoDispose
    .family<
      VerificationCodeController,
      VerificationCodeState,
      VerificationCodePurpose
    >((ref, purpose) {
      return VerificationCodeController(
        ref.watch(authRepositoryProvider),
        purpose,
      );
    });
