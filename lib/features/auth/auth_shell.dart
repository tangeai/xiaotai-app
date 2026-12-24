import 'package:flutter/material.dart';
import 'package:thingconnect/app/app_theme.dart';
import 'package:thingconnect/core/ui/app_brand.dart';
import 'package:thingconnect/core/ui/app_components.dart';

class AuthShell extends StatelessWidget {
  const AuthShell({
    required this.title,
    required this.subtitle,
    required this.child,
    this.titleBrand,
    this.footerAction,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final String? titleBrand;
  final Widget? footerAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 56,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Padding(
                          padding: EdgeInsets.only(left: 28),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: AppBrand(
                              key: Key('auth-brand'),
                              markSize: 48,
                              textSize: 28,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppSurface(
                          padding: const EdgeInsets.all(28),
                          borderColor: AppColors.line,
                          shadow: AppShadows.floating,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _AuthTitle(title: title, brand: titleBrand),
                              const SizedBox(height: AppSpacing.xs),
                              _AuthSubtitle(text: subtitle),
                              const SizedBox(height: AppSpacing.xl),
                              child,
                              if (footerAction != null) ...<Widget>[
                                const SizedBox(height: AppSpacing.sm),
                                Center(child: footerAction!),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        const Text(
                          'IoT 实时音视频连接 · Powered by tange.ai',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.subtle,
                            fontSize: 11,
                            letterSpacing: 0.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AuthTitle extends StatelessWidget {
  const _AuthTitle({required this.title, this.brand});

  final String title;
  final String? brand;

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.headlineSmall;
    final brandValue = brand;
    if (brandValue == null || brandValue.isEmpty) {
      return Text(title, style: titleStyle);
    }
    return Wrap(
      alignment: WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: <Widget>[
        Text(title, style: titleStyle),
        const Text('·', style: TextStyle(color: AppColors.subtle)),
        Text(
          brandValue,
          style: titleStyle?.copyWith(
            color: AppColors.primary,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _AuthSubtitle extends StatelessWidget {
  const _AuthSubtitle({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    const brand = 'XiaoTai.Chat';
    final brandIndex = text.indexOf(brand);
    final baseStyle = Theme.of(context).textTheme.bodyMedium;
    if (brandIndex < 0) {
      return Text(text, style: baseStyle);
    }

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: <InlineSpan>[
          TextSpan(text: text.substring(0, brandIndex)),
          TextSpan(
            text: brand,
            style: baseStyle?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
            ),
          ),
          TextSpan(text: text.substring(brandIndex + brand.length)),
        ],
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
