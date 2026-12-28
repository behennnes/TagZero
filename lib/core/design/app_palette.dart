import 'package:material_ui/material_ui.dart';

/// Palet eksplisit TagZero.
///
/// Dua tema resmi:
/// - gelap (default): "Sharp Technical Utility"
/// - terang (alternatif): "Warm Editorial Catalog"
///
/// Warna merek pada logo (krem, kuning, mint) hanya dipakai sebagai aset merek;
/// token di bawah dipakai untuk seluruh permukaan, teks, dan aksi aplikasi.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.action,
    required this.onAction,
    required this.accentFree,
    required this.accentUrgent,
    required this.accentDanger,
    required this.brandCream,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color action;
  final Color onAction;

  /// Hanya untuk status Gratis / diskon / Rp0.
  final Color accentFree;

  /// Hanya untuk batas waktu kurang dari 24 jam.
  final Color accentUrgent;

  /// Hanya untuk galat dan aksi destruktif.
  final Color accentDanger;

  /// Warna krem yang diambil dari latar logo; dipakai sebagai tile merek.
  final Color brandCream;

  static const Color brandCreamValue = Color(0xFFF3F0E7);
  static const Color brandInk = Color(0xFF19171A);

  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    background: Color(0xFF0F1115),
    surface: Color(0xFF161920),
    surfaceElevated: Color(0xFF1D212B),
    border: Color(0xFF262A34),
    textPrimary: Color(0xFFF1F3F6),
    textSecondary: Color(0xFF8C94A4),
    action: Color(0xFFE6E9EF),
    onAction: Color(0xFF0F1115),
    accentFree: Color(0xFF10B981),
    accentUrgent: Color(0xFFF59E0B),
    accentDanger: Color(0xFFEF4444),
    brandCream: brandCreamValue,
  );

  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    background: Color(0xFFF5F3EE),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFECE8DF),
    border: Color(0xFFE2DDD3),
    textPrimary: Color(0xFF181816),
    textSecondary: Color(0xFF66625A),
    action: Color(0xFF181816),
    onAction: Color(0xFFF5F3EE),
    accentFree: Color(0xFF166534),
    accentUrgent: Color(0xFFC8431B),
    accentDanger: Color(0xFFB91C1C),
    brandCream: brandCreamValue,
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? action,
    Color? onAction,
    Color? accentFree,
    Color? accentUrgent,
    Color? accentDanger,
    Color? brandCream,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      action: action ?? this.action,
      onAction: onAction ?? this.onAction,
      accentFree: accentFree ?? this.accentFree,
      accentUrgent: accentUrgent ?? this.accentUrgent,
      accentDanger: accentDanger ?? this.accentDanger,
      brandCream: brandCream ?? this.brandCream,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      action: Color.lerp(action, other.action, t)!,
      onAction: Color.lerp(onAction, other.onAction, t)!,
      accentFree: Color.lerp(accentFree, other.accentFree, t)!,
      accentUrgent: Color.lerp(accentUrgent, other.accentUrgent, t)!,
      accentDanger: Color.lerp(accentDanger, other.accentDanger, t)!,
      brandCream: Color.lerp(brandCream, other.brandCream, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
