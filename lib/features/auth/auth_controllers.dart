import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:thingconnect/features/auth/auth_models.dart';
import 'package:thingconnect/features/auth/auth_repository.dart';
import 'package:thingconnect/features/auth/session_controller.dart';

class AuthActionState {
  const AuthActionState({this.isLoading = false, this.errorMessage});

  final bool isLoading;
  final String? errorMessage;
}

class LoginController extends StateNotifier<AuthActionState> {
  LoginController(this._repository, this._sessionController)
    : super(const AuthActionState());

  final AuthRepository _repository;
  final SessionController _sessionController;

  Future<bool> submit({
    required String email,
    required String password,
    CaptchaToken? captchaToken,
  }) async {
    if (state.isLoading) {
      return false;
    }
    state = const AuthActionState(isLoading: true);
    try {
      final credentials = await _repository.signIn(
        email: email,
        password: password,
        captchaToken: captchaToken,
      );
      await _sessionController.completeSignIn(credentials);
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = AuthActionState(errorMessage: AuthErrorMessages.from(error));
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
    required String email,
    required String password,
    required String code,
  }) async {
    if (state.isLoading) {
      return false;
    }
    state = const AuthActionState(isLoading: true);
    try {
      final credentials = await _repository.register(
        email: email,
        password: password,
        code: code,
      );
      await _sessionController.completeSignIn(credentials);
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = AuthActionState(errorMessage: AuthErrorMessages.from(error));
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
    required String email,
    required String password,
    required String code,
  }) async {
    if (state.isLoading) {
      return false;
    }
    state = const AuthActionState(isLoading: true);
    try {
      await _repository.resetPassword(
        email: email,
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
        state = AuthActionState(errorMessage: AuthErrorMessages.from(error));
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

  Future<bool> send({required String email, CaptchaToken? captchaToken}) async {
    if (state.isSending || state.isCoolingDown) {
      return false;
    }
    state = const VerificationCodeState(isSending: true);
    try {
      switch (_purpose) {
        case VerificationCodePurpose.registration:
          await _repository.sendRegistrationCode(
            email: email,
            captchaToken: captchaToken,
          );
        case VerificationCodePurpose.passwordReset:
          await _repository.sendPasswordResetCode(
            email: email,
            captchaToken: captchaToken,
          );
      }
      if (!mounted) {
        return false;
      }
      state = VerificationCodeState(secondsRemaining: cooldownSeconds);
      _startTimer();
      return true;
    } on Object catch (error) {
      if (mounted) {
        state = VerificationCodeState(
          errorMessage: AuthErrorMessages.from(error),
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
