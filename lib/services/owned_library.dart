import '../models/account_sync.dart';
import '../models/owned_game.dart';
import '../models/store_platform.dart';
import '../models/user_models.dart';
import 'ownership_matcher.dart';

/// Menggabungkan library hasil sinkronisasi resmi dan koleksi manual.
///
/// Aturan deduplikasi:
/// - hanya dalam platform yang sama;
/// - Steam memakai `steamAppId` bila ada, lalu judul ternormalisasi;
/// - itch.io dan entri manual memakai judul ternormalisasi;
/// - hasil sinkron diproses lebih dulu sehingga diprioritaskan saat duplikat.
List<OwnedGame> buildOwnedGameLibrary({
  required Iterable<AccountSyncRecord> libraryRecords,
  required Iterable<UserGameEntry> manualEntries,
}) {
  final result = <OwnedGame>[];
  final seenTitles = <String>{};
  final seenSteamApps = <int>{};

  String scopeKey(BookmarkPlatform? platform, String fallbackStore) =>
      platform?.name ?? 'store:${fallbackStore.trim().toLowerCase()}';

  bool isDuplicate({
    required BookmarkPlatform? platform,
    required String store,
    required String normalizedTitle,
    required int? steamAppId,
  }) {
    if (steamAppId != null &&
        platform == BookmarkPlatform.steam &&
        seenSteamApps.contains(steamAppId)) {
      return true;
    }
    if (normalizedTitle.isEmpty) return false;
    return seenTitles.contains('${scopeKey(platform, store)}|$normalizedTitle');
  }

  void markSeen({
    required BookmarkPlatform? platform,
    required String store,
    required String normalizedTitle,
    required int? steamAppId,
  }) {
    if (normalizedTitle.isNotEmpty) {
      seenTitles.add('${scopeKey(platform, store)}|$normalizedTitle');
    }
    if (steamAppId != null && platform == BookmarkPlatform.steam) {
      seenSteamApps.add(steamAppId);
    }
  }

  for (final record in libraryRecords) {
    final platform = BookmarkPlatform.fromStore(record.provider);
    for (final game in record.games) {
      final normalized = normalizeGameTitle(game.title);
      final appId = game.steamAppId;
      if (isDuplicate(
        platform: platform,
        store: record.provider,
        normalizedTitle: normalized,
        steamAppId: appId,
      )) {
        continue;
      }
      final fallbackKey = normalized.isEmpty ? game.id : normalized;
      result.add(
        OwnedGame(
          key:
              'sync:${record.provider}:${platform == BookmarkPlatform.steam && appId != null ? appId : fallbackKey}',
          title: game.title,
          store: record.provider,
          platform: platform,
          provider: record.provider,
          playtimeMinutes: game.playtimeMinutes,
          gameUrl: game.url,
          coverUrl: game.coverUrl,
          steamAppId: appId,
        ),
      );
      markSeen(
        platform: platform,
        store: record.provider,
        normalizedTitle: normalized,
        steamAppId: appId,
      );
    }
  }

  for (final entry in manualEntries) {
    final platform = BookmarkPlatform.fromStore(entry.store);
    final normalized = normalizeGameTitle(entry.title);
    final appId = entry.steamAppId;
    if (isDuplicate(
      platform: platform,
      store: entry.store,
      normalizedTitle: normalized,
      steamAppId: appId,
    )) {
      continue;
    }
    result.add(
      OwnedGame(
        key: 'manual:${entry.itemId}',
        title: entry.title,
        store: entry.store,
        platform: platform,
        provider: entry.store,
        gameUrl: entry.targetUrl,
        steamAppId: appId,
        manualEntry: entry,
      ),
    );
    markSeen(
      platform: platform,
      store: entry.store,
      normalizedTitle: normalized,
      steamAppId: appId,
    );
  }

  return List<OwnedGame>.unmodifiable(result);
}
