import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants.dart';
import '../../models/catalog_item.dart';
import '../../models/promo_source.dart';
import 'api_support.dart';

class CheapSharkDealsPage {
  const CheapSharkDealsPage({
    required this.items,
    required this.totalPageCount,
  });

  final List<SourcePromo> items;
  final int totalPageCount;
}

/// Client harga diskon PC CheapShark (tanpa API key).
///
/// Redirect `cheapshark.com/redirect?dealID=...` hanya dibentuk sebagai
/// [SourcePromo.targetUrl] untuk dibuka di browser eksternal.
class CheapSharkClient {
  CheapSharkClient(
    this.client, {
    DateTime Function()? clock,
    this.timeout = defaultApiTimeout,
  }) : _clock = clock ?? DateTime.now;

  final http.Client client;
  final DateTime Function() _clock;
  final Duration timeout;

  Future<Map<String, String>> fetchStores() async {
    final uri = Uri.parse('${Endpoints.cheapSharkApiBaseUrl}/stores');
    final decoded = await apiGetJson(
      client,
      uri,
      timeout: timeout,
      clock: _clock,
    );
    if (decoded is! List) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Daftar toko CheapShark tidak dapat dibaca.',
      );
    }
    final stores = <String, String>{};
    for (final raw in decoded) {
      if (raw is! Map) continue;
      final id = raw['storeID']?.toString().trim() ?? '';
      final name = raw['storeName'];
      if (id.isEmpty || name is! String || name.trim().isEmpty) continue;
      if (raw['isActive'] == 0 || raw['isActive'] == '0') continue;
      stores[id] = name.trim();
    }
    if (stores.isEmpty) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Daftar toko CheapShark kosong.',
      );
    }
    return stores;
  }

  Future<CheapSharkDealsPage> fetchDeals({
    Map<String, String> stores = const <String, String>{},
    int pageNumber = 0,
    int pageSize = 60,
    String? storeID,
    String? sortBy,
    bool? desc,
    int? lowerPrice,
    int? upperPrice,
    int? metacritic,
    int? steamRating,
    int? minimumReviewCount,
    int? maxAge,
    String? title,
    bool? exact,
    bool? aaa,
    bool? steamworks,
    bool? onSale,
  }) async {
    final query = <String, String>{
      'pageNumber': '${pageNumber < 0 ? 0 : pageNumber}',
      'pageSize': '${pageSize.clamp(1, 60)}',
      if (storeID != null && storeID.trim().isNotEmpty)
        'storeID': storeID.trim(),
      if (sortBy != null && sortBy.trim().isNotEmpty) 'sortBy': sortBy.trim(),
      if (desc != null) 'desc': desc ? '1' : '0',
      if (lowerPrice != null && lowerPrice >= 0) 'lowerPrice': '$lowerPrice',
      if (upperPrice != null && upperPrice >= 0) 'upperPrice': '$upperPrice',
      if (metacritic != null && metacritic >= 0) 'metacritic': '$metacritic',
      if (steamRating != null && steamRating >= 0)
        'steamRating': '$steamRating',
      if (minimumReviewCount != null && minimumReviewCount >= 0)
        'minimumReviewCount': '$minimumReviewCount',
      if (maxAge != null && maxAge >= 0) 'maxAge': '$maxAge',
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      if (exact != null) 'exact': exact ? '1' : '0',
      if (aaa != null) 'AAA': aaa ? '1' : '0',
      if (steamworks != null) 'steamworks': steamworks ? '1' : '0',
      if (onSale != null) 'onSale': onSale ? '1' : '0',
    };
    final uri = Uri.parse('${Endpoints.cheapSharkApiBaseUrl}/deals')
        .replace(queryParameters: query);
    final response = await apiGet(client, uri, timeout: timeout, clock: _clock);
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on Object {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Daftar diskon CheapShark tidak dapat dibaca.',
      );
    }
    if (decoded is! List) {
      throw const ApiException(
        ApiFailureKind.invalidResponse,
        'Daftar diskon CheapShark tidak dapat dibaca.',
      );
    }
    final totalPages =
        int.tryParse(headerValue(response, 'x-total-page-count') ?? '') ?? 1;
    return CheapSharkDealsPage(
      items: parseCheapSharkDeals(
        decoded,
        stores: stores,
        nowUtc: _clock().toUtc(),
      ),
      totalPageCount: totalPages < 1 ? 1 : totalPages,
    );
  }
}

/// Parser murni agar join toko dan deduplikasi `gameID` dapat diuji langsung.
List<SourcePromo> parseCheapSharkDeals(
  List<Object?> raw, {
  required Map<String, String> stores,
  required DateTime nowUtc,
}) {
  final byGame = <String, SourcePromo>{};
  final order = <String>[];
  for (final entry in raw) {
    if (entry is! Map) continue;
    final map = Map<String, dynamic>.from(entry);
    final title = map['title'] is String
        ? stripHtml(map['title'] as String).trim()
        : '';
    final dealId = map['dealID']?.toString().trim() ?? '';
    if (title.isEmpty || dealId.isEmpty) continue;
    final rawGameId = map['gameID']?.toString().trim() ?? '';
    final gameId = rawGameId.isEmpty ? dealId : rawGameId;
    final id = 'cs-$gameId';

    final sale = parseFlexibleDouble(map['salePrice']);
    if (sale == null) continue;
    var normal = parseFlexibleDouble(map['normalPrice']) ?? 0;
    final savings = parseFlexibleDouble(map['savings']);
    if (normal <= sale && savings != null && savings > 0 && savings < 100) {
      normal = sale / (1 - savings / 100);
    }
    if (normal < sale) normal = sale;

    final storeId = map['storeID']?.toString().trim() ?? '';
    final store = stores[storeId]?.trim();
    final storeName = (store == null || store.isEmpty) ? 'CheapShark' : store;
    final metacriticRaw = parseFlexibleInt(map['metacriticScore']);
    final metacritic = metacriticRaw == null || metacriticRaw <= 0
        ? null
        : metacriticRaw.clamp(0, 100);
    final steamRaw = parseFlexibleInt(map['steamRatingPercent']);
    final rating = steamRaw == null || steamRaw <= 0
        ? null
        : steamRaw.clamp(0, 100);
    final reviewsRaw = parseFlexibleInt(map['steamRatingCount']);
    final reviews = reviewsRaw == null || reviewsRaw < 0 ? null : reviewsRaw;
    final steamAppRaw = parseFlexibleInt(map['steamAppID']);
    final steamAppId = steamAppRaw == null || steamAppRaw <= 0
        ? null
        : steamAppRaw;

    final regularPrice = normal > 0 && sale >= normal;
    final promo = SourcePromo(
      id: id,
      title: title,
      store: storeName,
      platforms: const <String>['PC'],
      promoType: 'Full Game',
      category: PromoCategory.sale,
      description: regularPrice
          ? 'Harga normal $title di $storeName. '
                'Harga Rupiah mengikuti kurs aktif.'
          : 'Diskon $title di $storeName. Harga Rupiah mengikuti kurs aktif.',
      targetUrl: Endpoints.cheapSharkRedirectUrl(dealId),
      normalPriceUsd: normal,
      salePriceUsd: sale,
      startsAtUtc: parseUnixSeconds(map['lastChange']) ?? nowUtc,
      imageUrl: safeImageUrl(map['thumb']),
      ratingPercent: rating,
      reviewCount: reviews,
      metacriticScore: metacritic,
      steamAppId: steamAppId,
      source: PromoSource.cheapShark,
    );
    if (byGame.containsKey(id)) {
      // Entri berikutnya dianggap paling baru: ID game tetap sama, tetapi
      // redirect dan harga mengikuti deal terbaru.
      byGame[id] = promo;
    } else {
      byGame[id] = promo;
      order.add(id);
    }
  }
  return <SourcePromo>[for (final id in order) byGame[id]!];
}
