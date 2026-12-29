import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../parsers.dart';

enum ApiFailureKind { network, timeout, http, rateLimited, invalidResponse }

/// Galat API yang aman ditampilkan sebagai status sumber di UI.
class ApiException implements Exception {
  const ApiException(
    this.kind,
    this.message, {
    this.statusCode,
    this.retryAfter,
  });

  final ApiFailureKind kind;
  final String message;
  final int? statusCode;
  final Duration? retryAfter;

  @override
  String toString() => 'ApiException($kind, $statusCode, $message)';
}

const Duration defaultApiTimeout = Duration(seconds: 12);
const String httpUserAgent =
    'TagZero/1.0 (+https://github.com/behennnes/TagZero)';

String? headerValue(http.BaseResponse response, String name) {
  final wanted = name.toLowerCase();
  for (final entry in response.headers.entries) {
    if (entry.key.toLowerCase() == wanted) return entry.value;
  }
  return null;
}

Future<http.Response> apiGet(
  http.Client client,
  Uri uri, {
  required Duration timeout,
  DateTime Function()? clock,
  Map<String, String>? headers,
}) async {
  final mergedHeaders = <String, String>{
    'Accept': 'application/json',
    'User-Agent': httpUserAgent,
    ...?headers,
  };
  late http.Response response;
  try {
    response = await client.get(uri, headers: mergedHeaders).timeout(timeout);
  } on TimeoutException {
    throw const ApiException(
      ApiFailureKind.timeout,
      'Permintaan melewati batas waktu.',
    );
  } on ApiException {
    rethrow;
  } on Object {
    throw const ApiException(
      ApiFailureKind.network,
      'Koneksi ke sumber data tidak tersedia.',
    );
  }

  if (response.statusCode == 429) {
    final now = (clock ?? DateTime.now)().toUtc();
    final retry = RetryAfterParser.parse(
      headerValue(response, 'retry-after'),
      now: now,
    );
    throw ApiException(
      ApiFailureKind.rateLimited,
      'Sumber data meminta jeda sebelum permintaan berikutnya.',
      statusCode: 429,
      retryAfter: retry,
    );
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw ApiException(
      ApiFailureKind.http,
      'Sumber data mengembalikan status ${response.statusCode}.',
      statusCode: response.statusCode,
    );
  }
  return response;
}

Future<Object?> apiGetJson(
  http.Client client,
  Uri uri, {
  required Duration timeout,
  DateTime Function()? clock,
  Map<String, String>? headers,
}) async {
  final response = await apiGet(
    client,
    uri,
    timeout: timeout,
    clock: clock,
    headers: headers,
  );
  try {
    return jsonDecode(utf8.decode(response.bodyBytes));
  } on Object {
    throw const ApiException(
      ApiFailureKind.invalidResponse,
      'Format respons sumber data tidak dapat dibaca.',
    );
  }
}

/// Menerima angka JSON maupun string seperti `"9.99"`, `"$19.99"`, atau `"N/A"`.
double? parseFlexibleDouble(Object? raw, {bool allowNegative = false}) {
  double? value;
  if (raw is num) {
    value = raw.toDouble();
  } else if (raw is String) {
    var cleaned = raw.trim().replaceAll(RegExp(r'[^0-9,.\-]'), '');
    if (cleaned.contains(',') && cleaned.contains('.')) {
      cleaned = cleaned.replaceAll(',', '');
    } else if (cleaned.contains(',')) {
      cleaned = cleaned.replaceAll(',', '.');
    }
    if (cleaned.isEmpty) return null;
    value = double.tryParse(cleaned);
  }
  if (value == null || !value.isFinite) return null;
  if (!allowNegative && value < 0) return null;
  return value;
}

int? parseFlexibleInt(Object? raw) {
  final value = parseFlexibleDouble(raw);
  if (value == null) return null;
  return value.round();
}

DateTime? parseApiDate(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty ||
      text.toUpperCase() == 'N/A' ||
      text.toUpperCase() == 'NULL') {
    return null;
  }
  final parsed = DateTime.tryParse(text);
  return parsed?.toUtc();
}

DateTime? parseUnixSeconds(Object? raw) {
  final seconds = parseFlexibleInt(raw);
  if (seconds == null || seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
}

/// Cover art hanya diterima lewat HTTPS. URL HTTP langsung memakai placeholder.
String? safeImageUrl(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri.toString();
}

String stripHtml(String input) {
  final withoutTags = input.replaceAll(RegExp(r'<[^>]*>'), ' ');
  final decoded = withoutTags
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');
  return decoded.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String normalizePromoTitle(String input) {
  var value = input.toLowerCase().trim();
  const removable = <String>{
    'epic games',
    'epic games store',
    'epic',
    'pc',
    'windows',
    'steam',
    'gog',
    'giveaway',
    'free',
    'free game',
    'android',
    'ios',
    'console',
    'playstation',
    'xbox',
    'nintendo switch',
  };
  value = value.replaceAllMapped(RegExp(r'[\(\[\{]([^\)\]\}]*)[\)\]\}]'), (
    match,
  ) {
    final inner = match.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
    return removable.contains(inner) ? ' ' : ' ${match.group(0)} ';
  });
  value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  var changed = true;
  while (changed) {
    changed = false;
    for (final suffix in const <String>['free giveaway', 'giveaway']) {
      if (value == suffix) {
        value = '';
        changed = true;
      } else if (value.endsWith(' $suffix')) {
        value = value
            .substring(0, value.length - suffix.length - 1)
            .replaceAll(RegExp(r'[\-:|]\s*$'), '')
            .trim();
        changed = true;
      }
    }
  }
  value = value
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return value;
}

String stableHash(String input) {
  var hash = 0x811c9dc5;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

List<String> mapPlatforms(Object? raw, {List<String> fallback = const []}) {
  final values = <String>[];
  if (raw is List) {
    values.addAll(raw.whereType<String>());
  } else if (raw is String) {
    values.addAll(raw.split(RegExp(r'[,/|]')));
  }
  final mapped = <String>{};
  for (final value in values) {
    final lower = value.toLowerCase();
    if (lower.trim().isEmpty) continue;
    if (lower.contains('android')) {
      mapped.add('Android');
    } else if (lower.contains('ios') ||
        lower.contains('iphone') ||
        lower.contains('ipad')) {
      mapped.add('iOS');
    } else if (lower.contains('xbox') ||
        lower.contains('playstation') ||
        lower.contains('ps3') ||
        lower.contains('ps4') ||
        lower.contains('ps5') ||
        lower.contains('switch') ||
        lower.contains('nintendo') ||
        lower.contains('console')) {
      mapped.add('Console');
    } else if (lower.contains('pc') ||
        lower.contains('windows') ||
        lower.contains('mac') ||
        lower.contains('linux') ||
        lower.contains('steam') ||
        lower.contains('epic') ||
        lower.contains('gog') ||
        lower.contains('itch')) {
      mapped.add('PC');
    }
  }
  if (mapped.isEmpty) mapped.addAll(fallback);
  if (mapped.isEmpty) mapped.add('PC');
  const order = <String>['PC', 'Android', 'iOS', 'Console'];
  final ordered = mapped.where(order.contains).toList()
    ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  return ordered;
}
