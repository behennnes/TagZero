import 'package:http/http.dart' as http;

import '../../models/catalog_item.dart';
import '../../models/promo_source.dart';
import 'api_support.dart';

/// Client best-effort promo gratis Epic Games Store.
///
/// Seluruh bagian respons diperiksa secara defensif; perubahan schema cukup
/// membuat sumber ini dilewati tanpa menggagalkan refresh lain.
class EpicGamesClient {
  EpicGamesClient(
    this.client, {
    DateTime Function()? clock,
    this.timeout = defaultApiTimeout,
  }) : _clock = clock ?? DateTime.now;

  static final Uri endpoint = Uri.parse(
    'https://store-site-backend-static.ak.epicgames.com/'
    'freeGamesPromotions?locale=en-US&country=ID&allowCountries=ID',
  );

  final http.Client client;
  final DateTime Function() _clock;
  final Duration timeout;

  Future<List<SourcePromo>> fetchFreeGames() async {
    final now = _clock().toUtc();
    final decoded = await apiGetJson(
      client,
      endpoint,
      timeout: timeout,
      clock: _clock,
    );
    if (decoded is! Map) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Respons Epic Games tidak dikenali.',
      );
    }
    final data = decoded['data'];
    final catalog = data is Map ? data['Catalog'] : null;
    final searchStore = catalog is Map ? catalog['searchStore'] : null;
    final elements = searchStore is Map ? searchStore['elements'] : null;
    if (elements is! List) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Daftar promo Epic Games tidak ditemukan.',
      );
    }

    final result = <SourcePromo>[];
    final seen = <String>{};
    for (final raw in elements) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final title = map['title'] is String
          ? stripHtml(map['title'] as String)
          : '';
      if (title.isEmpty) continue;
      final offer = _selectOffer(map['promotions'], now);
      if (offer == null) continue;

      final rawId = map['id']?.toString().trim() ?? '';
      final base = rawId.isEmpty
          ? stableHash('${normalizePromoTitle(title)}|PC')
          : rawId;
      final id = 'epic-$base';
      if (!seen.add(id)) continue;

      final offerType = map['offerType']?.toString().toLowerCase() ?? '';
      final promoType = offerType.contains('dlc') ? 'DLC' : 'Full Game';
      final slug = _productSlug(map);
      final targetUrl = slug == null
          ? 'https://store.epicgames.com/en-US/free-games'
          : 'https://store.epicgames.com/en-US/p/$slug';
      final description = stripHtml(
        map['description'] is String ? map['description'] as String : '',
      );
      final originalUsd = _originalPriceUsd(map['currentPrice']);
      result.add(
        SourcePromo(
          id: id,
          title: title,
          store: 'Epic Games Store',
          platforms: const <String>['PC'],
          promoType: promoType,
          category: PromoCategory.free,
          description: description.isEmpty
              ? 'Klaim $title gratis di Epic Games Store selama periode promo.'
              : description,
          targetUrl: targetUrl,
          normalPriceUsd: originalUsd,
          salePriceUsd: 0,
          startsAtUtc: offer.start,
          endsAtUtc: offer.end,
          imageUrl: _imageUrl(map['keyImages']),
          source: PromoSource.epicGames,
        ),
      );
    }
    return result;
  }

  static ({DateTime start, DateTime? end})? _selectOffer(
    Object? rawPromotions,
    DateTime now,
  ) {
    if (rawPromotions is! Map) return null;
    final promotions = Map<String, dynamic>.from(rawPromotions);
    for (final key in const <String>[
      'promotionalOffers',
      'upcomingPromotionalOffers',
    ]) {
      final groups = promotions[key];
      if (groups is! List) continue;
      for (final group in groups) {
        if (group is! Map || group['promotionalOffers'] is! List) continue;
        for (final offerRaw in group['promotionalOffers'] as List) {
          if (offerRaw is! Map) continue;
          final setting = offerRaw['discountSetting'];
          final discount = setting is Map
              ? parseFlexibleInt(setting['discountPercentage'])
              : null;
          if (discount != 0) continue;
          final start = parseApiDate(offerRaw['startDate']);
          final end = parseApiDate(offerRaw['endDate']);
          if (start == null) continue;
          final active =
              !start.isAfter(now) && (end == null || end.isAfter(now));
          final upcoming = start.isAfter(now);
          if (key == 'promotionalOffers' && active) {
            return (start: start, end: end);
          }
          if (key == 'upcomingPromotionalOffers' && upcoming) {
            return (start: start, end: end);
          }
        }
      }
    }
    return null;
  }

  static String? _productSlug(Map<String, dynamic> map) {
    String? candidate;
    for (final key in const <String>['productSlug', 'urlSlug']) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) {
        candidate = value.trim();
        break;
      }
    }
    if (candidate == null) return null;
    if (candidate.endsWith('/home')) {
      candidate = candidate.substring(0, candidate.length - 5);
    }
    candidate = candidate.replaceAll(RegExp(r'^/+|/+$'), '');
    if (candidate.isEmpty) return null;
    return candidate
        .split('/')
        .where((part) => part.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('/');
  }

  static double _originalPriceUsd(Object? rawPrice) {
    if (rawPrice is! Map) return 0;
    final total = rawPrice['totalPrice'];
    if (total is! Map) return 0;
    final currency = total['currencyCode']?.toString().toUpperCase();
    if (currency != null && currency != 'USD') return 0;
    final cents = parseFlexibleDouble(total['originalPrice']);
    if (cents == null || cents <= 0) return 0;
    return cents / 100;
  }

  static String? _imageUrl(Object? rawImages) {
    if (rawImages is! List) return null;
    const priorities = <String>[
      'OfferImageWide',
      'DieselStoreFrontWide',
      'Thumbnail',
      'OfferImageTall',
    ];
    for (final wanted in priorities) {
      for (final image in rawImages) {
        if (image is! Map) continue;
        if (image['type']?.toString() != wanted) continue;
        final url = safeImageUrl(image['url']);
        if (url != null) return url;
      }
    }
    for (final image in rawImages) {
      if (image is! Map) continue;
      final url = safeImageUrl(image['url']);
      if (url != null) return url;
    }
    return null;
  }
}
