import 'package:flutter/material.dart';

/// Product-level color tokens shared by every feature.
///
/// The palette uses cool, luminous neutrals so large mobile surfaces stay
/// clear instead of reading as grey. Emerald green carries primary actions
/// and selected states, while white remains the dominant content surface.
abstract final class AppColors {
  static const ink = Color(0xFF142C29);
  static const inkSoft = Color(0xFF142C29);
  static const muted = Color(0xFF5C736C);
  static const subtle = Color(0xFF8A948E);
  static const disabled = Color(0xFF8A948E);

  static const line = Color(0xFFE3EAE6);
  static const lineStrong = Color(0xFFB7E1C9);
  static const background = Color(0xFFF4F7F5);
  static const surface = Color(0xFFFFFFFF);
  static const controlSurface = Color(0xFFF2F5F3);
  static const surfaceMuted = Color(0xFFF2F5F3);
  static const surfaceStrong = Color(0xFFE7EEEA);

  static const primary = Color(0xFF07C160);
  static const primaryPressed = Color(0xFF087A41);
  static const primarySoft = Color(0xFFEBF5EF);
  static const info = Color(0xFF2563EB);
  static const infoSoft = Color(0xFFEEF5FC);
  static const success = Color(0xFF087A41);
  static const successSoft = Color(0xFFEBF5EF);
  static const danger = Color(0xFFC8332B);
  static const dangerSoft = Color(0xFFFDF2F2);
  static const warning = Color(0xFFA76516);
  static const warningSoft = Color(0xFFFBF4E8);

  static const stage = Color(0xFF101917);
  static const brandInk = primaryPressed;
  static const brandBorder = lineStrong;
  static const onlineBorder = Color(0xFFA8D4BE);
  static const dangerBorder = Color(0xFFF5C2C0);
  static const infoBorder = Color(0xFFCFE2F5);
  static const warningBorder = Color(0xFFEEDDBF);
}

abstract final class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;
}

abstract final class AppRadii {
  static const small = 8.0;
  static const control = 10.0;
  static const card = 12.0;
  static const large = 20.0;
  static const authCard = 18.0;
  static const pill = 999.0;
}

abstract final class AppLayout {
  static const compactPagePadding = 16.0;
  static const pagePadding = 20.0;
  static const maxContentWidth = 1120.0;
  static const maxReadableWidth = 720.0;
  static const maxFormWidth = 520.0;
}

abstract final class AppShadows {
  static const surface = <BoxShadow>[
    BoxShadow(color: Color(0x0A152238), blurRadius: 20, offset: Offset(0, 7)),
  ];

  static const floating = <BoxShadow>[
    BoxShadow(color: Color(0x16152238), blurRadius: 22, offset: Offset(0, 8)),
  ];

  static const selected = <BoxShadow>[
    BoxShadow(color: Color(0x1A344054), blurRadius: 9, offset: Offset(0, 2)),
  ];
}

abstract final class AppTheme {
  static ThemeData get light {
    final baseTheme = ThemeData(useMaterial3: true);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
          primary: AppColors.primary,
          secondary: AppColors.primary,
          surface: AppColors.surface,
          error: AppColors.danger,
        ).copyWith(
          onPrimary: Colors.white,
          onSecondary: Colors.white,
          onSurface: AppColors.ink,
          surfaceContainerLowest: AppColors.surface,
          surfaceContainerLow: AppColors.background,
          surfaceContainer: AppColors.surfaceMuted,
          surfaceContainerHigh: AppColors.surfaceStrong,
          outline: AppColors.lineStrong,
          outlineVariant: AppColors.line,
          shadow: AppColors.ink,
        );

    final textTheme = baseTheme.textTheme
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink)
        .copyWith(
          headlineMedium: baseTheme.textTheme.headlineMedium?.copyWith(
            color: AppColors.ink,
            fontSize: 30,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
          headlineSmall: baseTheme.textTheme.headlineSmall?.copyWith(
            color: AppColors.ink,
            fontSize: 25,
            height: 1.25,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.55,
          ),
          titleLarge: baseTheme.textTheme.titleLarge?.copyWith(
            color: AppColors.ink,
            fontSize: 21,
            height: 1.3,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.25,
          ),
          titleMedium: baseTheme.textTheme.titleMedium?.copyWith(
            color: AppColors.ink,
            fontSize: 16,
            height: 1.35,
            fontWeight: FontWeight.w600,
          ),
          titleSmall: baseTheme.textTheme.titleSmall?.copyWith(
            color: AppColors.inkSoft,
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: baseTheme.textTheme.bodyLarge?.copyWith(
            color: AppColors.muted,
            fontSize: 16,
            height: 1.5,
          ),
          bodyMedium: baseTheme.textTheme.bodyMedium?.copyWith(
            color: AppColors.ink,
            fontSize: 14,
            height: 1.5,
          ),
          bodySmall: baseTheme.textTheme.bodySmall?.copyWith(
            color: AppColors.subtle,
            fontSize: 12,
            height: 1.45,
          ),
          labelLarge: baseTheme.textTheme.labelLarge?.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
          labelMedium: baseTheme.textTheme.labelMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        );

    final controlShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      textTheme: textTheme,
      chipTheme: ChipThemeData(
        secondarySelectedColor: AppColors.primarySoft,
        selectedColor: AppColors.primarySoft,
        surfaceTintColor: Colors.transparent,
        side: WidgetStateBorderSide.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const BorderSide(color: AppColors.brandBorder)
              : null,
        ),
      ),
      scaffoldBackgroundColor: AppColors.background,
      dividerColor: AppColors.line,
      disabledColor: AppColors.disabled,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        toolbarHeight: 60,
        titleSpacing: AppLayout.pagePadding,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: AppColors.line)),
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        floatingLabelBehavior: FloatingLabelBehavior.never,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        hintStyle: const TextStyle(color: AppColors.subtle),
        labelStyle: const TextStyle(color: AppColors.muted),
        floatingLabelStyle: const TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: AppColors.subtle,
        suffixIconColor: AppColors.muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: const BorderSide(color: AppColors.lineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: const BorderSide(color: AppColors.lineStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.surfaceStrong,
          disabledForegroundColor: AppColors.subtle,
          elevation: 0,
          overlayColor: Colors.white.withValues(alpha: 0.1),
          shape: controlShape,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: AppColors.inkSoft,
          disabledForegroundColor: AppColors.disabled,
          backgroundColor: AppColors.surface,
          side: const BorderSide(
            color: AppColors.lineStrong,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
          shape: controlShape,
          elevation: 0,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: AppColors.primary,
          disabledForegroundColor: AppColors.disabled,
          shape: controlShape,
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.muted,
          disabledForegroundColor: AppColors.disabled,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 3,
        focusElevation: 3,
        hoverElevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x33181714),
        constraints: const BoxConstraints(minWidth: 320, maxWidth: 420),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.large),
          side: const BorderSide(color: AppColors.lineStrong),
        ),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: AppColors.surface,
        modalBarrierColor: Color(0x66181714),
        showDragHandle: true,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(8),
          shadowColor: const WidgetStatePropertyAll(Color(0x24181714)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.control),
              side: const BorderSide(color: AppColors.line),
            ),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: AppColors.surfaceStrong,
        circularTrackColor: AppColors.surfaceStrong,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.inkSoft,
        elevation: 4,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.inkSoft,
          borderRadius: BorderRadius.circular(AppRadii.small),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}
