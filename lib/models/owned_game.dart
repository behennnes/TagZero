import 'store_platform.dart';
import 'user_models.dart';

/// Satu baris tampilan mode "Dimiliki".
///
/// Model ini hanya view-model turunan; data aslinya tetap berasal dari cache
/// sinkronisasi akun dan koleksi manual [UserGameEntry]. Tidak pernah
/// disimpan atau mengubah data library resmi.
class OwnedGame {
  const OwnedGame({
    required this.key,
    required this.title,
    required this.store,
    required this.platform,
    required this.provider,
    this.playtimeMinutes,
    this.gameUrl,
    this.coverUrl,
    this.steamAppId,
    this.manualEntry,
  });

  final String key;
  final String title;
  final String store;
  final BookmarkPlatform? platform;
  final String provider;
  final int? playtimeMinutes;
  final String? gameUrl;
  final String? coverUrl;
  final int? steamAppId;

  /// Non-null hanya untuk entri koleksi manual yang boleh dihapus/di-Urungkan.
  final UserGameEntry? manualEntry;

  bool get isManual => manualEntry != null;

  String get id => key;
}
