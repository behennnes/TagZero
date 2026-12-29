import 'package:material_ui/material_ui.dart';

import '../../core/design/app_theme.dart';

/// Avatar persegi kecil dari hasil sync. Hanya HTTPS; bila gagal/kosong
/// memakai monogram provider di kotak gelap netral.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({
    super.key,
    required this.provider,
    required this.imageUrl,
    this.size = 42,
  });

  final String provider;
  final String? imageUrl;
  final double size;

  static const Color _fallbackBackground = Color(0xFF1D212B);
  static const Color _fallbackForeground = Color(0xFFE6E9EF);

  bool get _canLoad {
    final url = imageUrl?.trim() ?? '';
    if (url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Widget _fallback() {
    final initial = provider.trim().isEmpty
        ? '?'
        : provider.trim().substring(0, 1).toUpperCase();
    return ColoredBox(
      color: _fallbackBackground,
      child: Center(
        child: Text(
          initial,
          style: const TextStyle(
            fontFamily: AppTheme.uiFont,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _fallbackForeground,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (size * dpr).round().clamp(64, 256);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _fallbackBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x33E6E9EF), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: _canLoad
          ? Image.network(
              imageUrl!,
              fit: BoxFit.cover,
              cacheWidth: cacheWidth,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _fallback(),
            )
          : _fallback(),
    );
  }
}
