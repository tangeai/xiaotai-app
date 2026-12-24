import 'dart:async';

import 'package:flutter/widgets.dart';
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

// In-memory only. Each purpose has its own history across route changes.
// Keep timestamps, never codes or registration grants.
class VerificationHistory {
  VerificationHistory({this.now = DateTime.now});
  final DateTime Function() now;
  final _sentUntil = <AuthAccount, DateTime>{};
  final _cooldowns = <AuthAccount, ({DateTime end, bool limited})>{};
  Timer? _cleanup;

  bool wasSentTo(AuthAccount account) =>
      _sentUntil[account]?.isAfter(now()) ?? false;

  void record(AuthAccount account, Duration cooldown, {required bool sent}) {
    final time = now();
    if (sent) _sentUntil[account] = time.add(const Duration(minutes: 15));
    _cooldowns[account] = (end: time.add(cooldown), limited: !sent);
    _cleanup ??= Timer.periodic(const Duration(minutes: 1), (_) {
      final time = now();
      _sentUntil.removeWhere((_, end) => !end.isAfter(time));
      _cooldowns.removeWhere((_, entry) => !entry.end.isAfter(time));
      if (_sentUntil.isEmpty && _cooldowns.isEmpty) dispose();
    });
  }

  VerificationCodeState status(AuthAccount account, Duration tick) {
    final entry = _cooldowns[account];
    if (entry == null) return const VerificationCodeState();
    final left = entry.end.difference(now()).inMicroseconds;
    if (left <= 0) return const VerificationCodeState();
    return VerificationCodeState(
      secondsRemaining: (left / tick.inMicroseconds).ceil(),
      errorMessage: entry.limited ? '操作过于频繁，请稍后重试' : null,
    );
  }

  void dispose() {
    _cleanup?.cancel();
    _cleanup = null;
  }
}

final verificationHistoryProvider =
    Provider.family<VerificationHistory, VerificationCodePurpose>((
      ref,
      purpose,
    ) {
      final history = VerificationHistory();
      ref.onDispose(history.dispose);
      return history;
    });

class VerificationCodeController extends StateNotifier<VerificationCodeState> {
  VerificationCodeController(
    this._repository,
    this._purpose, {
    this.cooldownSeconds = 60,
    this.tickDuration = const Duration(seconds: 1),
    VerificationHistory? history,
  }) : _history = history ?? VerificationHistory(),
       _ownsHistory = history == null,
       super(const VerificationCodeState());

  final VerificationHistory _history;
  final bool _ownsHistory;
  AuthAccount? _selected;

  final AuthRepository _repository;
  final VerificationCodePurpose _purpose;
  final int cooldownSeconds;
  final Duration tickDuration;
  Timer? _timer;
  bool get blocked => state.isSending || state.isCoolingDown;
  bool wasSentTo(AuthAccount account) => _history.wasSentTo(account);

  void select(AuthAccount account) {
    _selected = account;
    _timer?.cancel();
    state = _history.status(account, tickDuration);
    if (state.isCoolingDown) _startTimer();
  }

  void refresh() {
    final account = _selected;
    if (account == null || !state.isCoolingDown) return;
    state = _history.status(account, tickDuration);
    if (!state.isCoolingDown) _timer?.cancel();
  }

  Future<bool> send({
    required AuthAccount account,
    CaptchaToken? captchaToken,
  }) async {
    if (state.isSending) return false;
    if (_selected != account) select(account);
    if (state.isCoolingDown) {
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
      if (!mounted) return false;
      _history.record(account, tickDuration * cooldownSeconds, sent: true);
      if (_selected != account) return false;
      select(account);
      return true;
    } on Object catch (error) {
      if (mounted) {
        final limited =
            error is AppFailure &&
            (error.businessCode == 429 || error.httpStatus == 429);
        if (limited) {
          _history.record(account, tickDuration * cooldownSeconds, sent: false);
        }
        if (_selected != account) return false;
        if (limited) {
          select(account);
        } else {
          state = VerificationCodeState(
            errorMessage: AuthErrorMessages.from(error, phone: account.phone),
          );
        }
      }
      return false;
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(tickDuration, (_) => refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_ownsHistory) _history.dispose();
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
      final controller = VerificationCodeController(
        ref.watch(authRepositoryProvider),
        purpose,
        history: ref.watch(verificationHistoryProvider(purpose)),
      );
      final lifecycle = AppLifecycleListener(onResume: controller.refresh);
      ref.onDispose(lifecycle.dispose);
      return controller;
    });
