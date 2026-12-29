import 'package:http/http.dart' as http;

import '../../core/constants.dart';
import 'api_support.dart';
import 'secret_redaction.dart';

class SteamProfile {
  const SteamProfile({
    required this.steamId64,
    required this.personaName,
    required this.visibilityState,
    this.profileUrl,
    this.avatarUrl,
  });

  final String steamId64;
  final String personaName;
  final int visibilityState;
  final String? profileUrl;
  final String? avatarUrl;

  bool get isPublic => visibilityState == 3;
}

class SteamOwnedGame {
  const SteamOwnedGame({
    required this.appId,
    required this.name,
    required this.playtimeMinutes,
  });

  final int appId;
  final String name;
  final int playtimeMinutes;
}

class SteamOwnedGames {
  SteamOwnedGames({
    required this.gameCount,
    required List<SteamOwnedGame> games,
  }) : games = List<SteamOwnedGame>.unmodifiable(games);

  final int gameCount;
  final List<SteamOwnedGame> games;

  int get totalPlaytimeMinutes =>
      games.fold<int>(0, (sum, game) => sum + game.playtimeMinutes);
}

class SteamProfilePrivateException implements Exception {
  const SteamProfilePrivateException([
    this.message = 'Detail game profil Steam ini privat atau tidak tersedia.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Hasil parsing input pengguna: SteamID64 langsung atau vanity slug.
class ParsedSteamIdentifier {
  const ParsedSteamIdentifier.id64(this.steamId64) : vanity = null;
  const ParsedSteamIdentifier.vanity(this.vanity) : steamId64 = null;

  final String? steamId64;
  final String? vanity;

  bool get isSteamId64 => steamId64 != null;
}

final RegExp _steamId64Pattern = RegExp(r'^\d{17}$');

/// Membersihkan trailing slash/query/fragment sebelum menentukan ID.
ParsedSteamIdentifier parseSteamIdentifier(String raw) {
  var text = raw.trim();
  if (text.isEmpty) {
    throw const FormatException('SteamID64 atau URL profil Steam wajib diisi.');
  }
  final queryIndex = text.indexOf('?');
  if (queryIndex >= 0) text = text.substring(0, queryIndex);
  final fragmentIndex = text.indexOf('#');
  if (fragmentIndex >= 0) text = text.substring(0, fragmentIndex);
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  if (_steamId64Pattern.hasMatch(text)) {
    return ParsedSteamIdentifier.id64(text);
  }

  final lower = text.toLowerCase();
  if (lower.startsWith('steamcommunity.com/') ||
      lower.startsWith('www.steamcommunity.com/')) {
    text = 'https://$text';
  }
  final uri = Uri.tryParse(text);
  if (uri != null && uri.hasScheme) {
    final host = uri.host.toLowerCase();
    if (host != 'steamcommunity.com' && host != 'www.steamcommunity.com') {
      throw const FormatException('Host URL profil harus steamcommunity.com.');
    }
    final segments = uri.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
    if (segments.length >= 2 && segments[0] == 'profiles') {
      final id = segments[1].trim();
      if (_steamId64Pattern.hasMatch(id)) {
        return ParsedSteamIdentifier.id64(id);
      }
      throw const FormatException('SteamID64 pada URL /profiles tidak valid.');
    }
    if (segments.length >= 2 && segments[0] == 'id') {
      final vanity = segments[1].trim();
      if (vanity.isEmpty) {
        throw const FormatException('Vanity URL Steam kosong.');
      }
      return ParsedSteamIdentifier.vanity(vanity);
    }
    throw const FormatException(
      'URL harus berbentuk steamcommunity.com/id/<nama> atau /profiles/<SteamID64>.',
    );
  }

  if (text.contains('/') || text.contains(RegExp(r'\s'))) {
    throw const FormatException('Vanity URL Steam tidak valid.');
  }
  return ParsedSteamIdentifier.vanity(text);
}

String? _httpsText(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri.toString();
}

/// Client Steam Web API. Semua request memerlukan key milik pengguna.
class SteamApiClient {
  SteamApiClient(
    this.client, {
    DateTime Function()? clock,
    this.timeout = defaultApiTimeout,
  }) : _clock = clock ?? DateTime.now;

  final http.Client client;
  final DateTime Function() _clock;
  final Duration timeout;

  static const String _base = Endpoints.steamApiBaseUrl;

  Future<String> resolveVanityUrl({
    required String apiKey,
    required String vanity,
  }) async {
    final uri = Uri.parse('$_base/ISteamUser/ResolveVanityURL/v1/').replace(
      queryParameters: <String, String>{'key': apiKey, 'vanityurl': vanity},
    );
    final decoded = await _getJson(uri, apiKey);
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons ResolveVanityURL Steam tidak dapat dibaca.',
      );
    }
    final response = decoded['response'];
    if (response is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons ResolveVanityURL Steam tidak lengkap.',
      );
    }
    final success = parseFlexibleInt(response['success']);
    final steamId = response['steamid'];
    if (success != 1 ||
        steamId is! String ||
        !_steamId64Pattern.hasMatch(steamId)) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Vanity URL Steam tidak ditemukan.',
      );
    }
    return steamId;
  }

  Future<SteamProfile> fetchProfile({
    required String apiKey,
    required String steamId64,
  }) async {
    final uri = Uri.parse('$_base/ISteamUser/GetPlayerSummaries/v2/').replace(
      queryParameters: <String, String>{'key': apiKey, 'steamids': steamId64},
    );
    final decoded = await _getJson(uri, apiKey);
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons profil Steam tidak dapat dibaca.',
      );
    }
    final response = decoded['response'];
    if (response is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons profil Steam tidak lengkap.',
      );
    }
    final players = response['players'];
    if (players is! List || players.isEmpty || players.first is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Profil Steam tidak ditemukan.',
      );
    }
    final player = Map<String, dynamic>.from(players.first as Map);
    final steamId = player['steamid'];
    final personaName = player['personaname'];
    if (steamId is! String || steamId.trim().isEmpty) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'SteamID profil tidak tersedia.',
      );
    }
    final visibility =
        parseFlexibleInt(player['communityvisibilitystate']) ?? 1;
    return SteamProfile(
      steamId64: steamId.trim(),
      personaName: personaName is String && personaName.trim().isNotEmpty
          ? personaName.trim()
          : 'Steam ${steamId.trim()}',
      visibilityState: visibility,
      profileUrl: _httpsText(player['profileurl']),
      avatarUrl:
          safeImageUrl(player['avatarfull']) ??
          safeImageUrl(player['avatarmedium']),
    );
  }

  Future<SteamOwnedGames> fetchOwnedGames({
    required String apiKey,
    required String steamId64,
  }) async {
    final uri = Uri.parse('$_base/IPlayerService/GetOwnedGames/v1/').replace(
      queryParameters: <String, String>{
        'key': apiKey,
        'steamid': steamId64,
        'include_appinfo': '1',
        'include_played_free_games': '1',
      },
    );
    final decoded = await _getJson(uri, apiKey);
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons library Steam tidak dapat dibaca.',
      );
    }
    final response = decoded['response'];
    if (response is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons library Steam tidak lengkap.',
      );
    }
    final map = Map<String, dynamic>.from(response);
    if (map.isEmpty ||
        (!map.containsKey('game_count') && !map.containsKey('games'))) {
      throw const SteamProfilePrivateException();
    }

    final games = <SteamOwnedGame>[];
    final rawGames = map['games'];
    if (rawGames is List) {
      for (final raw in rawGames) {
        if (raw is! Map) continue;
        final game = Map<String, dynamic>.from(raw);
        final appId = parseFlexibleInt(game['appid']);
        final name = game['name'];
        if (appId == null || appId <= 0) continue;
        if (name is! String || name.trim().isEmpty) continue;
        final playtime = parseFlexibleInt(game['playtime_forever']) ?? 0;
        games.add(
          SteamOwnedGame(
            appId: appId,
            name: name.trim(),
            playtimeMinutes: playtime < 0 ? 0 : playtime,
          ),
        );
      }
    }
    final rawCount = parseFlexibleInt(map['game_count']);
    final count = rawCount == null || rawCount < 0 ? games.length : rawCount;
    return SteamOwnedGames(gameCount: count, games: games);
  }

  Future<Object?> _getJson(Uri uri, String apiKey) async {
    try {
      return await apiGetJson(client, uri, timeout: timeout, clock: _clock);
    } on ApiException catch (error) {
      throw ApiException(
        error.kind,
        redactSecret(error.message, apiKey),
        statusCode: error.statusCode,
        retryAfter: error.retryAfter,
      );
    }
  }
}
