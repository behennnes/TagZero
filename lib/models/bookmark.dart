import 'catalog_item.dart';

/// Platform yang dapat dipilih sebagai filter di tab Bookmark.
///
/// Nama store pada katalog tidak selalu sama dengan label platform, misalnya
/// `Epic Games Store` dipetakan ke `Epic Games`.
enum BookmarkPlatform {
  steam('Steam'),
  epicGames('Epic Games'),
  gog('GOG'),
  itchIo('itch.io'),
  googlePlay('Google Play');

  const BookmarkPlatform(this.label);

  final String label;

  static BookmarkPlatform? fromStore(String store) {
    final normalized = store.trim().toLowerCase();
    return switch (normalized) {
      'steam' => BookmarkPlatform.steam,
      'epic games' || 'epic games store' => BookmarkPlatform.epicGames,
      'gog' || 'gog.com' => BookmarkPlatform.gog,
      'itch.io' || 'itch' => BookmarkPlatform.itchIo,
      'google play' || 'google play store' => BookmarkPlatform.googlePlay,
      _ => null,
    };
  }
}

/// Snapshot promo yang disimpan sebagai bookmark.
///
/// Data item disimpan lengkap agar bookmark tetap terbaca saat offline dan
/// tidak hilang ketika item keluar dari feed promo.
class BookmarkEntry {
  const BookmarkEntry({required this.item, required this.bookmarkedAtUtc});

  final CatalogItem item;
  final DateTime bookmarkedAtUtc;

  BookmarkPlatform? get platform => BookmarkPlatform.fromStore(item.store);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'itemId': item.id,
    'title': item.title,
    'store': item.store,
    'platforms': item.platforms,
    'promoType': item.promoType,
    'category': item.category.id,
    'description': item.description,
    'targetUrl': item.targetUrl,
    'normalPriceIdr': item.normalPriceIdr,
    'salePriceIdr': item.salePriceIdr,
    'startsAtUtc': item.startsAtUtc.toUtc().toIso8601String(),
    'endsAtUtc': item.endsAtUtc?.toUtc().toIso8601String(),
    'ratingPercent': item.ratingPercent,
    'reviewCount': item.reviewCount,
    'imageUrl': item.imageUrl,
    'steamAppId': item.steamAppId,
    'source': item.source,
    'bookmarkedAtUtc': bookmarkedAtUtc.toUtc().toIso8601String(),
  };

  factory BookmarkEntry.fromJson(Map<String, dynamic> json) {
    String requireText(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Bookmark: "$key" tidak valid.');
      }
      return value.trim();
    }

    int requireInt(String key) {
      final value = json[key];
      if (value is int) return value;
      if (value is num && value.isFinite) return value.round();
      throw FormatException('Bookmark: "$key" harus angka.');
    }

    int? optionalInt(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is int) return value;
      if (value is num && value.isFinite) return value.round();
      throw FormatException('Bookmark: "$key" harus angka.');
    }

    DateTime requireDate(String key) {
      final raw = json[key];
      final parsed = raw is String ? DateTime.tryParse(raw) : null;
      if (parsed == null) {
        throw FormatException('Bookmark: "$key" bukan tanggal ISO-8601.');
      }
      return parsed.toUtc();
    }

    DateTime? optionalDate(String key) {
      final raw = json[key];
      if (raw == null) return null;
      final parsed = raw is String ? DateTime.tryParse(raw) : null;
      if (parsed == null) {
        throw FormatException('Bookmark: "$key" bukan tanggal ISO-8601.');
      }
      return parsed.toUtc();
    }

    String optionalText(String key, {String? fallback}) {
      final value = json[key];
      if (value == null) {
        if (fallback != null) return fallback;
        return '';
      }
      if (value is! String) {
        throw FormatException('Bookmark: "$key" harus teks.');
      }
      return value.trim();
    }

    final category = PromoCategory.tryParse(json['category']);
    if (category == null) {
      throw const FormatException('Bookmark: kategori tidak dikenal.');
    }
    final targetUrl = requireText('targetUrl');
    if (!targetUrl.startsWith('https://') && !targetUrl.startsWith('http://')) {
      throw const FormatException('Bookmark: targetUrl harus http(s).');
    }

    final rawPlatforms = json['platforms'];
    if (rawPlatforms is! List) {
      throw const FormatException('Bookmark: "platforms" harus berupa array.');
    }
    final platforms = rawPlatforms
        .whereType<String>()
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);

    final rawImage = json['imageUrl'];
    if (rawImage != null && rawImage is! String) {
      throw const FormatException('Bookmark: "imageUrl" harus teks.');
    }
    final imageUrl = rawImage is String && rawImage.trim().isNotEmpty
        ? rawImage.trim()
        : null;
    if (imageUrl != null && !imageUrl.startsWith('https://')) {
      throw const FormatException('Bookmark: "imageUrl" harus https.');
    }

    final rating = optionalInt('ratingPercent');
    if (rating != null && (rating < 0 || rating > 100)) {
      throw const FormatException('Bookmark: "ratingPercent" di luar rentang.');
    }
    final reviewCount = optionalInt('reviewCount');
    if (reviewCount != null && reviewCount < 0) {
      throw const FormatException('Bookmark: "reviewCount" tidak valid.');
    }
    final steamAppId = optionalInt('steamAppId');
    if (steamAppId != null && steamAppId <= 0) {
      throw const FormatException('Bookmark: "steamAppId" tidak valid.');
    }

    return BookmarkEntry(
      item: CatalogItem(
        id: requireText('itemId'),
        title: requireText('title'),
        store: requireText('store'),
        platforms: List<String>.unmodifiable(platforms),
        promoType: requireText('promoType'),
        category: category,
        description: optionalText('description'),
        targetUrl: targetUrl,
        normalPriceIdr: requireInt('normalPriceIdr'),
        salePriceIdr: requireInt('salePriceIdr'),
        startsAtUtc: requireDate('startsAtUtc'),
        endsAtUtc: optionalDate('endsAtUtc'),
        ratingPercent: rating,
        reviewCount: reviewCount,
        imageUrl: imageUrl,
        steamAppId: steamAppId,
        source: optionalText('source', fallback: 'TagZero'),
      ),
      bookmarkedAtUtc: requireDate('bookmarkedAtUtc'),
    );
  }
}
