import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/app/app_router.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_components.dart';

enum AuthScreen { login, register, recovery }

class AuthShell extends StatelessWidget {
  const AuthShell({
    required this.screen,
    required this.busy,
    required this.child,
    this.footerAction,
    super.key,
  });
  final AuthScreen screen;
  final bool busy;
  final Widget child;
  final Widget? footerAction;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const line = UnderlineInputBorder(
      borderSide: BorderSide(color: AppColors.line),
    );
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 410),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(15, 4, 0, 16),
                    child: Row(
                      key: const Key('auth-brand'),
                      children: [
                        Image.asset(
                          'assets/wechat/xiaotai-green-small.png',
                          width: 54,
                          height: 54,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '小钛',
                                style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '连接设备，随时相伴',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSurface(
                    radius: 14,
                    padding: const EdgeInsets.all(14),
                    shadow: null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (screen == AuthScreen.recovery)
                          const Text(
                            '找回密码',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        else
                          Row(
                            children: [
                              for (final tab in [
                                AuthScreen.login,
                                AuthScreen.register,
                              ])
                                Semantics(
                                  selected: screen == tab,
                                  button: true,
                                  child: TextButton(
                                    onPressed: busy || screen == tab
                                        ? null
                                        : () => context.go(
                                            tab == AuthScreen.login
                                                ? AppRoutes.login
                                                : AppRoutes.register,
                                          ),
                                    child: Column(
                                      children: [
                                        Text(
                                          tab == AuthScreen.login ? '登录' : '注册',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: screen == tab
                                                ? AppColors.ink
                                                : AppColors.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Container(
                                          width: 16,
                                          height: 3,
                                          color: screen == tab
                                              ? AppColors.primary
                                              : Colors.transparent,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        const SizedBox(height: 10),
                        Theme(
                          data: theme.copyWith(
                            textTheme: theme.textTheme.copyWith(
                              titleMedium: theme.textTheme.titleMedium
                                  ?.copyWith(fontSize: 14),
                            ),
                            inputDecorationTheme:
                                const InputDecorationThemeData(
                                  constraints: BoxConstraints(minHeight: 46),
                                  border: line,
                                  enabledBorder: line,
                                  focusedBorder: UnderlineInputBorder(
                                    borderSide: BorderSide(
                                      color: AppColors.primary,
                                    ),
                                  ),
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                ),
                          ),
                          child: child,
                        ),
                        if (footerAction != null) Center(child: footerAction!),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthFeatureNotice extends StatelessWidget {
  const AuthFeatureNotice({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return AppInlineNotice(message: message, tone: AppStatusTone.brand);
  }
}
