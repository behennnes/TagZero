import 'catalog_item.dart';

/// Sumber data live yang bisa muncul di katalog.
enum PromoSource {
  gamerPower('gamer_power', 'GamerPower', PromoCategory.free, optional: false),
  cheapShark('cheap_shark', 'CheapShark', PromoCategory.sale, optional: false),
  epicGames(
    'epic_games',
    'Epic Games Store',
    PromoCategory.free,
    optional: true,
  );

  const PromoSource(
    this.id,
    this.label,
    this.category, {
    required this.optional,
  });

  final String id;
  final String label;
  final PromoCategory category;

  /// Sumber tambahan yang boleh dilewati tanpa menggagalkan refresh.
  final bool optional;

  static PromoSource? tryParse(Object? raw) {
    for (final source in values) {
      if (source.id == raw) return source;
    }
    return null;
  }
}

/// Promo mentah dari API dalam satuan asal (harga dalam USD).
///
/// Konversi Rupiah baru dilakukan saat katalog dibentuk, sehingga perubahan
/// kurs tidak membuat snapshot cache menyimpan harga yang basi.
class SourcePromo {
  SourcePromo({
    required this.id,
    required this.title,
    required this.store,
    required this.platforms,
    required this.promoType,
    required this.category,
    required this.description,
    required this.targetUrl,
    required this.normalPriceUsd,
    required this.salePriceUsd,
    required this.startsAtUtc,
    required this.source,
    this.endsAtUtc,
    this.ratingPercent,
    this.reviewCount,
    this.imageUrl,
    this.metacriticScore,
    this.steamAppId,
  });

  final String id;
  final String title;
  final String store;
  final List<String> platforms;
  final String promoType;
  final PromoCategory category;
  final String description;
  final String targetUrl;
  final double normalPriceUsd;
  final double salePriceUsd;
  final DateTime startsAtUtc;
  final DateTime? endsAtUtc;
  final int? ratingPercent;
  final int? reviewCount;
  final String? imageUrl;
  final int? metacriticScore;
  final int? steamAppId;
  final PromoSource source;

  CatalogItem toCatalogItem({required double usdToIdr}) {
    final safeRate = usdToIdr.isFinite && usdToIdr > 0 ? usdToIdr : 1.0;
    int toIdr(double usd) {
      if (!usd.isFinite || usd <= 0) return 0;
      return (usd * safeRate).round();
    }

    return CatalogItem(
      id: id,
      title: title,
      store: store,
      platforms: List<String>.unmodifiable(platforms),
      promoType: promoType,
      category: category,
      description: description,
      targetUrl: targetUrl,
      normalPriceIdr: toIdr(normalPriceUsd),
      salePriceIdr: salePriceUsd <= 0 ? 0 : toIdr(salePriceUsd),
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      ratingPercent: ratingPercent,
      reviewCount: reviewCount,
      imageUrl: imageUrl,
      steamAppId: steamAppId,
      source: source.label,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'store': store,
    'platforms': platforms,
    'promoType': promoType,
    'category': category.id,
    'description': description,
    'targetUrl': targetUrl,
    'normalPriceUsd': normalPriceUsd,
    'salePriceUsd': salePriceUsd,
    'startsAtUtc': startsAtUtc.toUtc().toIso8601String(),
    'endsAtUtc': endsAtUtc?.toUtc().toIso8601String(),
    'ratingPercent': ratingPercent,
    'reviewCount': reviewCount,
    'imageUrl': imageUrl,
    'metacriticScore': metacriticScore,
    'steamAppId': steamAppId,
    'source': source.id,
  };

  /// Null-safe terhadap cache lama/rusak; entri yang tidak lengkap dilewati.
  static SourcePromo? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);

    String? text(String key, {bool allowEmpty = false}) {
      final value = map[key];
      if (value is! String) return null;
      final trimmed = value.trim();
      if (!allowEmpty && trimmed.isEmpty) return null;
      return trimmed;
    }

    double? number(String key) {
      final value = map[key];
      if (value is num && value.isFinite && value >= 0) return value.toDouble();
      return null;
    }

    int? integer(String key) {
      final value = map[key];
      if (value is int) return value;
      if (value is num && value.isFinite) return value.round();
      return null;
    }

    DateTime? date(String key, {required bool required}) {
      final value = map[key];
      if (value == null) return null;
      if (value is! String) return required ? DateTime(0) : null;
      final parsed = DateTime.tryParse(value);
      if (parsed == null) return required ? DateTime(0) : null;
      return parsed.toUtc();
    }

    final id = text('id');
    final title = text('title');
    final store = text('store');
    final promoType = text('promoType');
    final description = text('description', allowEmpty: true) ?? '';
    final targetUrl = text('targetUrl');
    final category = PromoCategory.tryParse(map['category']);
    final source = PromoSource.tryParse(map['source']);
    final normal = number('normalPriceUsd');
    final sale = number('salePriceUsd');
    final starts = date('startsAtUtc', required: true);
    if (id == null ||
        title == null ||
        store == null ||
        promoType == null ||
        targetUrl == null ||
        category == null ||
        source == null ||
        normal == null ||
        sale == null ||
        starts == null ||
        starts.millisecondsSinceEpoch == 0) {
      return null;
    }

    final rawPlatforms = map['platforms'];
    final platforms = rawPlatforms is List
        ? rawPlatforms
              .whereType<String>()
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    if (platforms.isEmpty) return null;

    final rating = integer('ratingPercent')?.clamp(0, 100);
    final reviews = integer('reviewCount');
    final metacritic = integer('metacriticScore')?.clamp(0, 100);
    final image = text('imageUrl');
    return SourcePromo(
      id: id,
      title: title,
      store: store,
      platforms: platforms,
      promoType: promoType,
      category: category,
      description: description,
      targetUrl: targetUrl,
      normalPriceUsd: normal,
      salePriceUsd: sale,
      startsAtUtc: starts,
      endsAtUtc: date('endsAtUtc', required: false),
      ratingPercent: rating,
      reviewCount: reviews == null || reviews < 0 ? null : reviews,
      imageUrl: image != null && image.startsWith('https://') ? image : null,
      metacriticScore: metacritic,
      steamAppId: _positiveInt(integer('steamAppId')),
      source: source,
    );
  }

  static int? _positiveInt(int? value) =>
      value == null || value <= 0 ? null : value;
}
