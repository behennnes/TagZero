import 'package:http/http.dart' as http;

import '../../core/constants.dart';
import '../../models/catalog_item.dart';
import '../../models/promo_source.dart';
import 'api_support.dart';

/// Client promo gratis GamerPower (tanpa API key).
class GamerPowerClient {
  GamerPowerClient(
    this.client, {
    DateTime Function()? clock,
    this.timeout = defaultApiTimeout,
  }) : _clock = clock ?? DateTime.now;

  final http.Client client;
  final DateTime Function() _clock;
  final Duration timeout;

  Future<List<SourcePromo>> fetchGiveaways() async {
    final now = _clock().toUtc();
    final uri = Uri.parse('${Endpoints.gamerPowerApiBaseUrl}/giveaways');
    final decoded = await apiGetJson(
      client,
      uri,
      timeout: timeout,
      clock: _clock,
    );
    if (decoded is Map) {
      if (decoded['status'] == 0 || decoded['status'] == '0') {
        return const <SourcePromo>[];
      }
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons GamerPower bukan daftar promo.',
      );
    }
    if (decoded is! List) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons GamerPower bukan daftar promo.',
      );
    }

    final result = <SourcePromo>[];
    final seen = <String>{};
    for (final raw in decoded) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final title = (map['title'] is String)
          ? stripHtml(map['title'] as String)
          : '';
      if (title.isEmpty) continue;
      final targetUrl = _httpsUrl(map['open_giveaway_url']);
      if (targetUrl == null) continue;

      final platforms = mapPlatforms(
        map['platforms'],
        fallback: const <String>['PC'],
      );
      final rawPlatforms = map['platforms'];
      final platformText = switch (rawPlatforms) {
        String value => value.toLowerCase(),
        List value => value
            .whereType<String>()
            .join(',')
            .toLowerCase(),
        _ => '',
      };
      final endAt = parseApiDate(map['end_date']);
      if (endAt != null && !endAt.isAfter(now)) continue;
      final startsAt = parseApiDate(map['published_date']) ?? now;

      final rawId = map['id'];
      final baseId = rawId == null
          ? stableHash('$title|${platforms.join(',')}')
          : rawId.toString();
      var id = 'gp-$baseId';
      var suffix = 1;
      while (!seen.add(id)) {
        id = 'gp-$baseId-${suffix++}';
      }

      final worth = parseFlexibleDouble(map['worth']) ?? 0;
      final description = stripHtml(
        map['description'] is String ? map['description'] as String : '',
      );
      result.add(
        SourcePromo(
          id: id,
          title: title,
          store: _storeFromPlatforms(platformText),
          platforms: platforms,
          promoType: _promoType(map['type']),
          category: PromoCategory.free,
          description: description.isEmpty
              ? 'Klaim $title gratis selama periode promo.'
              : description,
          targetUrl: targetUrl,
          normalPriceUsd: worth,
          salePriceUsd: 0,
          startsAtUtc: startsAt,
          endsAtUtc: endAt,
          imageUrl:
              safeImageUrl(map['thumbnail']) ?? safeImageUrl(map['image']),
          source: PromoSource.gamerPower,
        ),
      );
    }
    return result;
  }

  static String? _httpsUrl(Object? raw) {
    if (raw is! String) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return uri.toString();
  }

  static String _promoType(Object? raw) {
    final value = raw is String ? raw.toLowerCase() : '';
    if (value.contains('dlc')) return 'DLC';
    if (value.contains('loot')) return 'Loot';
    if (value.contains('beta')) return 'Beta';
    return 'Full Game';
  }

  static String _storeFromPlatforms(String platforms) {
    if (platforms.contains('epic')) return 'Epic Games Store';
    if (platforms.contains('gog')) return 'GOG';
    if (platforms.contains('prime gaming')) return 'Prime Gaming';
    if (platforms.contains('itch')) return 'itch.io';
    if (platforms.contains('steam')) return 'Steam';
    if (platforms.contains('google play')) return 'Google Play';
    return 'GamerPower';
  }
}
