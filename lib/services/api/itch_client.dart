import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants.dart';
import '../parsers.dart';
import 'api_support.dart';
import 'secret_redaction.dart';

class ItchProfile {
  const ItchProfile({
    required this.id,
    required this.username,
    required this.displayName,
    this.url,
    this.coverUrl,
  });

  final String? id;
  final String username;
  final String displayName;
  final String? url;
  final String? coverUrl;
}

class ItchOwnedKey {
  const ItchOwnedKey({
    required this.gameId,
    required this.title,
    this.url,
    this.coverUrl,
  });

  final String gameId;
  final String title;
  final String? url;
  final String? coverUrl;
}

class ItchOwnedKeysPage {
  ItchOwnedKeysPage({required List<ItchOwnedKey> keys, required this.rawEmpty})
    : keys = List<ItchOwnedKey>.unmodifiable(keys);

  final List<ItchOwnedKey> keys;

  /// True hanya bila `owned_keys` benar-benar kosong (`[]`, `{}`, atau absen).
  final bool rawEmpty;
}

String? _text(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

String? _idText(Object? raw) {
  if (raw is int) return '$raw';
  if (raw is num && raw.isFinite) return '${raw.round()}';
  return _text(raw);
}

String? _httpsUrl(Object? raw) {
  final text = _text(raw);
  if (text == null) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri.toString();
}

/// Client API itch.io modern (`api.itch.io`).
///
/// API key hanya dikirim lewat header `Authorization: Bearer ...`, tidak pernah
/// di query string maupun URL yang ditampilkan.
class ItchApiClient {
  ItchApiClient(
    this.client, {
    DateTime Function()? clock,
    this.timeout = defaultApiTimeout,
  }) : _clock = clock ?? DateTime.now;

  final http.Client client;
  final DateTime Function() _clock;
  final Duration timeout;

  static const String _base = Endpoints.itchApiBaseUrl;
  static const int pageSize = 50;

  Map<String, String> _headers(String apiKey) => <String, String>{
    'Accept': 'application/json',
    'User-Agent': httpUserAgent,
    'Authorization': 'Bearer $apiKey',
  };

  Future<ItchProfile> fetchProfile({required String apiKey}) async {
    final decoded = await _getJson(Uri.parse('$_base/profile'), apiKey: apiKey);
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons profil itch.io tidak dapat dibaca.',
      );
    }
    final rawUser = decoded['user'];
    if (rawUser is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Objek pengguna itch.io tidak ditemukan.',
      );
    }
    final user = Map<String, dynamic>.from(rawUser);
    final username = _text(user['username']);
    final displayName = _text(user['display_name']);
    if (username == null && displayName == null) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Nama pengguna itch.io tidak tersedia.',
      );
    }
    return ItchProfile(
      id: _idText(user['id']),
      username: username ?? displayName!,
      displayName: displayName ?? username!,
      url: _httpsUrl(user['url']),
      coverUrl: _httpsUrl(user['cover_url']),
    );
  }

  Future<ItchOwnedKeysPage> fetchOwnedKeysPage({
    required String apiKey,
    required int page,
  }) async {
    final uri = Uri.parse('$_base/profile/owned-keys').replace(
      queryParameters: <String, String>{
        'page': '${page < 1 ? 1 : page}',
        'per_page': '$pageSize',
      },
    );
    final decoded = await _getJson(uri, apiKey: apiKey);
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons library itch.io tidak dapat dibaca.',
      );
    }
    final raw = decoded['owned_keys'];
    final List<Object?> rawItems;
    if (raw == null) {
      rawItems = const <Object?>[];
    } else if (raw is List) {
      rawItems = raw;
    } else if (raw is Map) {
      // Respons kosong dapat berupa `{}` selain `[]`. Map non-kosong tetap
      // diproses defensif sebagai kumpulan nilai.
      rawItems = raw.isEmpty ? const <Object?>[] : raw.values.toList();
    } else {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Daftar owned_keys itch.io tidak valid.',
      );
    }

    final keys = <ItchOwnedKey>[];
    for (final rawItem in rawItems) {
      if (rawItem is! Map) continue;
      final item = Map<String, dynamic>.from(rawItem);
      final rawGame = item['game'];
      if (rawGame is! Map) continue;
      final game = Map<String, dynamic>.from(rawGame);
      final gameId = _idText(game['id']);
      final title = _text(game['title']);
      if (gameId == null || title == null) continue;
      keys.add(
        ItchOwnedKey(
          gameId: gameId,
          title: title,
          url: _httpsUrl(game['url']),
          coverUrl: _httpsUrl(game['cover_url']),
        ),
      );
    }
    return ItchOwnedKeysPage(keys: keys, rawEmpty: rawItems.isEmpty);
  }

  Future<Object?> _getJson(Uri uri, {required String apiKey}) async {
    late http.Response response;
    try {
      response = await client
          .get(uri, headers: _headers(apiKey))
          .timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        ApiFailureKind.timeout,
        'Permintaan ke itch.io melewati batas waktu.',
      );
    } on Object {
      throw const ApiException(
        ApiFailureKind.network,
        'Koneksi ke itch.io tidak tersedia.',
      );
    }

    Object? decoded;
    var decodeFailed = false;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on Object {
      decodeFailed = true;
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message =
          _errorMessage(decoded) ??
          'API itch.io mengembalikan status ${response.statusCode}.';
      final retryAfter = response.statusCode == 429
          ? RetryAfterParser.parse(
              headerValue(response, 'retry-after'),
              now: _clock().toUtc(),
            )
          : null;
      throw ApiException(
        response.statusCode == 429
            ? ApiFailureKind.rateLimited
            : ApiFailureKind.http,
        redactSecret(message, apiKey),
        statusCode: response.statusCode,
        retryAfter: retryAfter,
      );
    }
    if (decodeFailed) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Format respons itch.io tidak dapat dibaca.',
      );
    }
    return decoded;
  }

  String? _errorMessage(Object? decoded) {
    if (decoded is! Map) return null;
    final errors = decoded['errors'];
    if (errors is! List) return null;
    final parts = <String>[];
    for (final item in errors) {
      if (item is String && item.trim().isNotEmpty) {
        parts.add(item.trim());
      } else if (item is Map) {
        final message = _text(item['message']) ?? _text(item['detail']);
        if (message != null) parts.add(message);
      }
    }
    if (parts.isEmpty) return null;
    final joined = parts.join('; ');
    return joined.length > 240 ? '${joined.substring(0, 240)}…' : joined;
  }
}
