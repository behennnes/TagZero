import 'package:material_ui/material_ui.dart';

import 'app_palette.dart';

/// Tema Material 3 TagZero tanpa gradasi, bayangan, atau seed color.
abstract final class AppTheme {
  static const String uiFont = 'PlusJakartaSans';
  static const String monoFont = 'JetBrainsMono';

  static ThemeData dark() {
    return _build(
      palette: AppPalette.dark,
      scheme: ColorScheme.dark(
        primary: AppPalette.dark.action,
        onPrimary: AppPalette.dark.onAction,
        secondary: AppPalette.dark.surfaceElevated,
        onSecondary: AppPalette.dark.textPrimary,
        surface: AppPalette.dark.surface,
        onSurface: AppPalette.dark.textPrimary,
        error: AppPalette.dark.accentDanger,
        onError: AppPalette.dark.brandCream,
        outline: AppPalette.dark.border,
        outlineVariant: AppPalette.dark.border,
      ).copyWith(
        surfaceContainer: AppPalette.dark.surfaceElevated,
        surfaceContainerHigh: AppPalette.dark.surfaceElevated,
        onSurfaceVariant: AppPalette.dark.textSecondary,
      ),
    );
  }

  static ThemeData light() {
    return _build(
      palette: AppPalette.light,
      scheme: ColorScheme.light(
        primary: AppPalette.light.action,
        onPrimary: AppPalette.light.onAction,
        secondary: AppPalette.light.surfaceElevated,
        onSecondary: AppPalette.light.textPrimary,
        surface: AppPalette.light.surface,
        onSurface: AppPalette.light.textPrimary,
        error: AppPalette.light.accentDanger,
        onError: Colors.white,
        outline: AppPalette.light.border,
        outlineVariant: AppPalette.light.border,
      ).copyWith(
        surfaceContainer: AppPalette.light.surfaceElevated,
        surfaceContainerHigh: AppPalette.light.surfaceElevated,
        onSurfaceVariant: AppPalette.light.textSecondary,
      ),
    );
  }

  static ThemeData _build({
    required AppPalette palette,
    required ColorScheme scheme,
  }) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: palette.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      fontFamily: uiFont,
    );

    final textTheme = base.textTheme
        .apply(
          fontFamily: uiFont,
          bodyColor: palette.textPrimary,
          displayColor: palette.textPrimary,
        )
        .copyWith(
          headlineLarge: TextStyle(
            fontFamily: uiFont,
            fontSize: 32,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: palette.textPrimary,
          ),
          headlineSmall: TextStyle(
            fontFamily: uiFont,
            fontSize: 22,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: palette.textPrimary,
          ),
          titleMedium: TextStyle(
            fontFamily: uiFont,
            fontSize: 16,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: palette.textPrimary,
          ),
          bodyMedium: TextStyle(
            fontFamily: uiFont,
            fontSize: 14,
            height: 1.45,
            fontWeight: FontWeight.w400,
            color: palette.textPrimary,
          ),
          bodySmall: TextStyle(
            fontFamily: uiFont,
            fontSize: 12,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: palette.textSecondary,
          ),
          labelLarge: TextStyle(
            fontFamily: uiFont,
            fontSize: 14,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: palette.textPrimary,
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: 1,
        space: 1,
      ),
      iconTheme: IconThemeData(color: palette.textPrimary, size: 22),
    );
  }
}
