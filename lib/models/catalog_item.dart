import 'store_platform.dart';

/// Taksonomi data promo: item gratis atau item dari jalur harga/diskon.
enum PromoCategory {
  free('free', 'Gratis'),
  sale('sale', 'Diskon');

  const PromoCategory(this.id, this.label);

  final String id;
  final String label;

  static PromoCategory? tryParse(Object? raw) {
    if (raw == free.id) return free;
    if (raw == sale.id) return sale;
    return null;
  }
}

/// Satu promo di katalog (seed lokal pada tahap ini).
class CatalogItem {
  CatalogItem({
    required this.id,
    required this.title,
    required this.store,
    required this.platforms,
    required this.promoType,
    required this.category,
    required this.description,
    required this.targetUrl,
    required this.normalPriceIdr,
    required this.salePriceIdr,
    required this.startsAtUtc,
    this.endsAtUtc,
    this.ratingPercent,
    this.reviewCount,
    this.imageUrl,
    this.steamAppId,
    this.source = 'TagZero Seed',
  });

  final String id;
  final String title;
  final String store;
  final List<String> platforms;
  final String promoType;
  final PromoCategory category;
  final String description;

  /// URL resmi toko/sumber promo; hanya dibuka di browser eksternal.
  final String targetUrl;
  final int normalPriceIdr;
  final int salePriceIdr;
  final DateTime startsAtUtc;
  final DateTime? endsAtUtc;

  /// Persentase ulasan positif 0–100 (null bila sumber tidak menyediakan).
  final int? ratingPercent;
  final int? reviewCount;

  /// Cover art HTTPS dari sumber promo; `null` memakai monogram lokal.
  final String? imageUrl;

  /// ID aplikasi Steam bila sumber menyediakannya; dipakai pencocokan library.
  final int? steamAppId;
  final String source;

  int get effectivePriceIdr => salePriceIdr < 0 ? 0 : salePriceIdr;

  int get discountPercent {
    if (normalPriceIdr <= 0) return 0;
    if (salePriceIdr <= 0) return 100;
    if (salePriceIdr >= normalPriceIdr) return 0;
    final raw = ((normalPriceIdr - salePriceIdr) * 100 / normalPriceIdr)
        .round();
    return raw.clamp(0, 100);
  }

  int get savingsIdr {
    final diff = normalPriceIdr - effectivePriceIdr;
    return diff < 0 ? 0 : diff;
  }

  bool get isGiveaway => effectivePriceIdr <= 0;
  bool get hasRating => ratingPercent != null;
  bool get isFreeCategory => category == PromoCategory.free;

  /// Item dari CheapShark `onSale=0`: harga jual sama dengan harga normal.
  bool get isRegularPrice =>
      category == PromoCategory.sale &&
      normalPriceIdr > 0 &&
      salePriceIdr >= normalPriceIdr;

  /// Promo diskon aktif (bukan harga normal).
  bool get isDiscountPromo =>
      category == PromoCategory.sale && !isRegularPrice;

  BookmarkPlatform? get storePlatform => BookmarkPlatform.fromStore(store);

  /// Skor nilai sederhana untuk sort `nilaiTerbaik`: diskon × rating.
  int get valueScore {
    final rating = ratingPercent ?? 50;
    return discountPercent * rating;
  }

  /// Inisial monogram untuk thumbnail flat lokal (maks. 2 huruf).
  String get monogram {
    final words = title
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'TZ';
    if (words.length == 1) {
      final word = words.first;
      return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }
}
