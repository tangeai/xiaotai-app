import 'package:flutter/material.dart';
import 'package:thingconnect/app/app_theme.dart';

enum AppStatusTone { neutral, brand, info, success, warning, danger }

class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    required this.title,
    required this.subtitle,
    this.count,
    this.trailing,
    this.trailingInTitleRow = false,
    this.showSubtitle = true,
    this.titleStyle,
    this.subtitleStyle,
    super.key,
  });

  final String title;
  final String subtitle;
  final int? count;
  final Widget? trailing;
  final bool trailingInTitleRow;
  final bool showSubtitle;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;

  @override
  Widget build(BuildContext context) {
    final hasInlineTrailing = trailingInTitleRow && trailing != null;
    final titleAndCount = <Widget>[
      Flexible(
        child: Text(
          title,
          style: titleStyle ?? Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      if (count != null) ...<Widget>[
        const SizedBox(width: AppSpacing.xs),
        AppCountBadge(count: count!),
      ],
    ];
    final titleRow = Row(
      children: <Widget>[
        if (hasInlineTrailing)
          Expanded(child: Row(children: titleAndCount))
        else
          ...titleAndCount,
        if (hasInlineTrailing) ...<Widget>[
          const SizedBox(width: AppSpacing.md),
          trailing!,
        ],
      ],
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        titleRow,
        if (showSubtitle) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            subtitle,
            style: subtitleStyle ?? Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ],
    );
    if (trailingInTitleRow || trailing == null) {
      return content;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: content),
        const SizedBox(width: AppSpacing.md),
        trailing!,
      ],
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    required this.title,
    this.description,
    this.count,
    this.trailing,
    this.titleStyle,
    super.key,
  });

  final String title;
  final String? description;
  final int? count;
  final Widget? trailing;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      title,
                      style:
                          titleStyle ?? Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (count != null) ...<Widget>[
                    const SizedBox(width: 6),
                    AppCountBadge(count: count!, compact: true),
                  ],
                ],
              ),
              if (description != null) ...<Widget>[
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  description!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

class AppCountBadge extends StatelessWidget {
  const AppCountBadge({required this.count, this.compact = false, super.key});

  final int count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: compact ? 22 : 32),
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 9,
          vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppColors.primary,
          fontSize: compact ? 10 : 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AppSurface extends StatelessWidget {
  const AppSurface({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color = AppColors.surface,
    this.borderColor = AppColors.line,
    this.radius = AppRadii.card,
    this.shadow = AppShadows.surface,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final double radius;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
        boxShadow: shadow,
      ),
      child: child,
    );
  }
}

class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({
    required this.label,
    this.tone = AppStatusTone.neutral,
    this.icon,
    this.showDot = false,
    this.plain = false,
    this.fontSize = 14,
    super.key,
  });

  final String label;
  final AppStatusTone tone;
  final IconData? icon;
  final bool showDot;
  final bool plain;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final colors = _colorsFor(tone);
    final dotColor = tone == AppStatusTone.success
        ? AppColors.primary
        : colors.foreground;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: plain ? Colors.transparent : colors.background,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: plain ? null : Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showDot) ...<Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ] else if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: colors.foreground),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: colors.foreground,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class AppInlineNotice extends StatelessWidget {
  const AppInlineNotice({
    required this.message,
    this.tone = AppStatusTone.info,
    this.action,
    this.icon,
    super.key,
  });

  final String message;
  final AppStatusTone tone;
  final Widget? action;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = _colorsFor(tone);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Icon(
            icon ?? _defaultIconFor(tone),
            size: 18,
            color: colors.foreground,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.foreground,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

({Color foreground, Color background, Color border}) _colorsFor(
  AppStatusTone tone,
) {
  return switch (tone) {
    AppStatusTone.brand => (
      foreground: AppColors.primary,
      background: AppColors.primarySoft,
      border: const Color(0xFFD1FAE5),
    ),
    AppStatusTone.info => (
      foreground: AppColors.info,
      background: AppColors.infoSoft,
      border: const Color(0xFFD7E3F0),
    ),
    AppStatusTone.success => (
      foreground: AppColors.success,
      background: AppColors.successSoft,
      border: const Color(0xFFD1FAE5),
    ),
    AppStatusTone.warning => (
      foreground: AppColors.warning,
      background: AppColors.warningSoft,
      border: const Color(0xFFEEDDBF),
    ),
    AppStatusTone.danger => (
      foreground: AppColors.danger,
      background: AppColors.dangerSoft,
      border: const Color(0xFFF0D4D0),
    ),
    AppStatusTone.neutral => (
      foreground: AppColors.muted,
      background: AppColors.surfaceMuted,
      border: AppColors.line,
    ),
  };
}

IconData _defaultIconFor(AppStatusTone tone) {
  return switch (tone) {
    AppStatusTone.success => Icons.check_circle_outline_rounded,
    AppStatusTone.warning => Icons.info_outline_rounded,
    AppStatusTone.danger => Icons.error_outline_rounded,
    _ => Icons.info_outline_rounded,
  };
}
