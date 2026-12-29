import '../models/account_sync.dart';
import '../models/user_models.dart';
import 'api/api_support.dart';
import 'api/itch_client.dart';
import 'api/secret_redaction.dart';
import 'api/steam_client.dart';
import 'security/credential_store.dart';

class AccountSyncException implements Exception {
  const AccountSyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Mengorkestrasi sinkronisasi manual akun Steam/itch.io.
///
/// Key dibaca dari [CredentialStore] di dalam service dan tidak pernah
/// dikembalikan ke controller/UI atau dimasukkan ke snapshot.
class AccountSyncService {
  AccountSyncService({
    required this.credentials,
    required this.steam,
    required this.itch,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final CredentialStore credentials;
  final SteamApiClient steam;
  final ItchApiClient itch;
  final DateTime Function() _clock;

  static const int maxItchPages = 20;

  Future<AccountSyncRecord> sync(LinkedAccount account) async {
    final String key;
    try {
      key = (await credentials.read(account.id))?.trim() ?? '';
    } on Object {
      throw const AccountSyncException(
        'Kredensial aman tidak dapat dibaca di perangkat ini.',
      );
    }
    if (key.isEmpty) {
      throw const AccountSyncException(
        'API key belum tersimpan untuk akun ini.',
      );
    }
    final now = _clock().toUtc();
    try {
      switch (account.provider) {
        case 'Steam':
          return await _syncSteam(account, key, now);
        case 'itch.io':
          return await _syncItch(key, now);
        default:
          throw const AccountSyncException(
            'Provider ini tidak mendukung sinkronisasi API.',
          );
      }
    } on AccountSyncException catch (error) {
      throw AccountSyncException(redactSecret(error.message, key));
    } on SteamProfilePrivateException catch (error) {
      throw AccountSyncException(redactSecret(error.message, key));
    } on ApiException catch (error) {
      throw AccountSyncException(redactSecret(error.message, key));
    } on FormatException catch (error) {
      throw AccountSyncException(redactSecret(error.message, key));
    } on Object {
      throw const AccountSyncException(
        'Sinkronisasi gagal. Periksa koneksi dan kredensial lalu coba lagi.',
      );
    }
  }

  Future<AccountSyncRecord> _syncSteam(
    LinkedAccount account,
    String key,
    DateTime now,
  ) async {
    final identifier = account.identifier?.trim() ?? '';
    if (identifier.isEmpty) {
      throw const AccountSyncException(
        'Isi Pengidentifikasi / URL Profil Steam terlebih dahulu.',
      );
    }
    final parsed = parseSteamIdentifier(identifier);
    final steamId =
        parsed.steamId64 ??
        await steam.resolveVanityUrl(apiKey: key, vanity: parsed.vanity!);
    final profile = await steam.fetchProfile(apiKey: key, steamId64: steamId);

    if (!profile.isPublic) {
      return AccountSyncRecord(
        provider: 'Steam',
        status: AccountSyncStatus.profilePrivate,
        lastAttemptAtUtc: now,
        lastSuccessAtUtc: now,
        message: 'Profil Steam ini tidak publik. Ubah visibilitas profil dan detail game menjadi Publik.',
        displayName: profile.personaName,
        profileUrl: profile.profileUrl,
        avatarUrl: profile.avatarUrl,
      );
    }

    try {
      final owned = await steam.fetchOwnedGames(
        apiKey: key,
        steamId64: profile.steamId64,
      );
      final games = owned.games
          .map(
            (game) => SyncedGame(
              id: 'steam-${game.appId}',
              title: game.name,
              playtimeMinutes: game.playtimeMinutes,
              steamAppId: game.appId,
            ),
          )
          .toList(growable: false);
      return AccountSyncRecord(
        provider: 'Steam',
        status: AccountSyncStatus.synced,
        lastAttemptAtUtc: now,
        lastSuccessAtUtc: now,
        displayName: profile.personaName,
        profileUrl: profile.profileUrl,
        avatarUrl: profile.avatarUrl,
        ownedCount: owned.gameCount,
        totalPlaytimeMinutes: owned.totalPlaytimeMinutes,
        games: games,
      );
    } on SteamProfilePrivateException {
      return AccountSyncRecord(
        provider: 'Steam',
        status: AccountSyncStatus.profilePrivate,
        lastAttemptAtUtc: now,
        lastSuccessAtUtc: now,
        message: 'Detail game profil Steam ini privat. Ubah "Game details" menjadi Publik.',
        displayName: profile.personaName,
        profileUrl: profile.profileUrl,
        avatarUrl: profile.avatarUrl,
      );
    }
  }

  Future<AccountSyncRecord> _syncItch(String key, DateTime now) async {
    final profile = await itch.fetchProfile(apiKey: key);
    final gamesById = <String, SyncedGame>{};
    final order = <String>[];
    var truncated = false;
    for (var page = 1; page <= maxItchPages; page++) {
      final result = await itch.fetchOwnedKeysPage(apiKey: key, page: page);
      if (result.rawEmpty) break;
      for (final item in result.keys) {
        if (gamesById.containsKey(item.gameId)) continue;
        gamesById[item.gameId] = SyncedGame(
          id: 'itch-${item.gameId}',
          title: item.title,
          url: item.url,
          coverUrl: item.coverUrl,
        );
        order.add(item.gameId);
      }
      if (page == maxItchPages) truncated = true;
    }
    final games = <SyncedGame>[for (final id in order) gamesById[id]!];
    return AccountSyncRecord(
      provider: 'itch.io',
      status: AccountSyncStatus.synced,
      lastAttemptAtUtc: now,
      lastSuccessAtUtc: now,
      displayName: profile.displayName,
      username: profile.username,
      profileUrl: profile.url,
      avatarUrl: profile.coverUrl,
      ownedCount: games.length,
      games: games,
      truncated: truncated,
    );
  }
}
