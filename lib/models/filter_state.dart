import 'catalog_item.dart';
import 'store_platform.dart';

const Object _unset = Object();

/// Opsi yang tersedia untuk filter lokal.
abstract final class FilterOptions {
  /// Filter OS lama tetap dihormati untuk preset/backup, tetapi baris chip
  /// utama katalog sekarang memakai platform toko.
  static const List<String> platforms = <String>[
    'PC',
    'Android',
    'iOS',
    'Console',
  ];
  static const List<String> promoTypes = <String>[
    'Full Game',
    'DLC',
    'Loot',
    'Beta',
  ];
  static const List<String> freeStores = <String>[
    'Epic Games Store',
    'Steam',
    'GOG',
    'Prime Gaming',
    'itch.io',
    'Google Play',
  ];
  static const List<String> saleStores = <String>[
    'Steam',
    'GOG',
    'Epic Games Store',
    'Humble Store',
    'Fanatical',
    'Green Man Gaming',
    'itch.io',
  ];
  static const List<String> allStores = <String>[
    'Steam',
    'Epic Games Store',
    'GOG',
    'itch.io',
    'Google Play',
    'Prime Gaming',
    'Humble Store',
    'Fanatical',
    'Green Man Gaming',
  ];
  static const List<BookmarkPlatform> storePlatforms = BookmarkPlatform.values;
  static const List<int> discountSteps = <int>[25, 50, 75, 90];
  static const List<int> ratingSteps = <int>[70, 80, 90];
  static const List<int> reviewSteps = <int>[50, 100, 500];
  static const List<int> maxPriceSteps = <int>[50000, 100000, 250000, 500000];

  static List<String> storesFor(PromoCategory category) =>
      category == PromoCategory.free ? freeStores : saleStores;
}

/// 12 mode pengurutan katalog.
enum SortOption {
  newest('terbaru', 'Terbaru'),
  discountDesc('diskonTertinggi', 'Diskon tertinggi'),
  priceAsc('hargaTerendah', 'Harga terendah'),
  priceDesc('hargaTertinggi', 'Harga tertinggi'),
  endingSoon('segeraBerakhir', 'Segera berakhir'),
  ratingDesc('ratingTertinggi', 'Rating tertinggi'),
  reviewsDesc('ulasanTerbanyak', 'Ulasan terbanyak'),
  savingsDesc('hematTerbesar', 'Hemat terbesar'),
  valueDesc('nilaiTerbaik', 'Nilai terbaik'),
  titleAsc('judulAZ', 'Judul A–Z'),
  titleDesc('judulZA', 'Judul Z–A'),
  storeAsc('tokoAZ', 'Toko A–Z');

  const SortOption(this.id, this.label);

  final String id;
  final String label;

  static SortOption? tryParse(Object? raw) {
    for (final option in values) {
      if (option.id == raw) return option;
    }
    return null;
  }

  static SortOption defaultFor(PromoCategory category) =>
      category == PromoCategory.free ? newest : discountDesc;

  static const SortOption unifiedDefault = newest;
}

/// Filter lengkap untuk katalog terpadu.
///
/// `selectedTypes` kosong berarti chip "Semua" (gratis + diskon aktif); isi
/// `{free}`, `{sale}`, atau keduanya untuk memilih kombinasi chip tipe.
/// `platforms` adalah filter OS lama yang tetap dihormati untuk preset/backup.
/// `storePlatform` adalah chip platform toko utama.
class FilterState {
  FilterState({
    this.query = '',
    this.exact = false,
    Set<String> platforms = const <String>{},
    Set<String> stores = const <String>{},
    Set<String> promoTypes = const <String>{},
    Set<PromoCategory> selectedTypes = const <PromoCategory>{},
    this.storePlatform,
    this.minDiscountPercent = 0,
    this.minRatingPercent = 0,
    this.minReviews = 0,
    this.maxPriceIdr,
  }) : platforms = Set<String>.unmodifiable(platforms),
       stores = Set<String>.unmodifiable(stores),
       promoTypes = Set<String>.unmodifiable(promoTypes),
       selectedTypes = Set<PromoCategory>.unmodifiable(selectedTypes);

  factory FilterState.empty() => FilterState();

  factory FilterState.fromJson(Map<String, dynamic> json) {
    Set<String> readSet(Object? raw) {
      if (raw is! List) return <String>{};
      return raw.whereType<String>().where((v) => v.trim().isNotEmpty).toSet();
    }

    int readInt(Object? raw, {int fallback = 0, int min = 0, int max = 1 << 30}) {
      if (raw is int) return raw.clamp(min, max);
      if (raw is num) return raw.round().clamp(min, max);
      if (raw is String) {
        return (int.tryParse(raw) ?? fallback).clamp(min, max);
      }
      return fallback;
    }

    final rawMax = json['maxPriceIdr'];
    final maxPrice = rawMax is num
        ? rawMax.round().clamp(0, 1 << 30)
        : rawMax is String
        ? int.tryParse(rawMax)?.clamp(0, 1 << 30)
        : null;
    final query = json['query'];
    final types = <PromoCategory>{};
    final rawTypes = json['selectedTypes'];
    if (rawTypes is List) {
      for (final value in rawTypes) {
        final parsed = PromoCategory.tryParse(value);
        if (parsed != null) types.add(parsed);
      }
    }
    final stores = readSet(json['stores'])
        .map((store) => store.trim())
        .where(FilterOptions.allStores.contains)
        .toSet();
    final platforms = readSet(json['platforms'])
        .where(FilterOptions.platforms.contains)
        .toSet();
    return FilterState(
      query: query is String ? query : '',
      exact: json['exact'] == true,
      platforms: platforms,
      stores: stores,
      promoTypes: readSet(json['promoTypes']),
      selectedTypes: types,
      storePlatform: BookmarkPlatform.tryParse(json['storePlatform']),
      minDiscountPercent: readInt(json['minDiscountPercent'], max: 100),
      minRatingPercent: readInt(json['minRatingPercent'], max: 100),
      minReviews: readInt(json['minReviews']),
      maxPriceIdr: maxPrice,
    );
  }

  final String query;
  final bool exact;
  final Set<String> platforms;
  final Set<String> stores;
  final Set<String> promoTypes;
  final Set<PromoCategory> selectedTypes;
  final BookmarkPlatform? storePlatform;
  final int minDiscountPercent;
  final int minRatingPercent;
  final int minReviews;
  final int? maxPriceIdr;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'query': query,
    'exact': exact,
    'platforms': platforms.toList()..sort(),
    'stores': stores.toList()..sort(),
    'promoTypes': promoTypes.toList()..sort(),
    'selectedTypes': selectedTypes.map((type) => type.id).toList()..sort(),
    'storePlatform': storePlatform?.name,
    'minDiscountPercent': minDiscountPercent,
    'minRatingPercent': minRatingPercent,
    'minReviews': minReviews,
    'maxPriceIdr': maxPriceIdr,
  };

  FilterState copyWith({
    String? query,
    bool? exact,
    Set<String>? platforms,
    Set<String>? stores,
    Set<String>? promoTypes,
    Set<PromoCategory>? selectedTypes,
    Object? storePlatform = _unset,
    int? minDiscountPercent,
    int? minRatingPercent,
    int? minReviews,
    Object? maxPriceIdr = _unset,
  }) {
    return FilterState(
      query: query ?? this.query,
      exact: exact ?? this.exact,
      platforms: platforms ?? this.platforms,
      stores: stores ?? this.stores,
      promoTypes: promoTypes ?? this.promoTypes,
      selectedTypes: selectedTypes ?? this.selectedTypes,
      storePlatform: identical(storePlatform, _unset)
          ? this.storePlatform
          : storePlatform as BookmarkPlatform?,
      minDiscountPercent:
          (minDiscountPercent ?? this.minDiscountPercent).clamp(0, 100),
      minRatingPercent: (minRatingPercent ?? this.minRatingPercent).clamp(
        0,
        100,
      ),
      minReviews: (minReviews ?? this.minReviews).clamp(0, 1 << 30),
      maxPriceIdr: identical(maxPriceIdr, _unset)
          ? this.maxPriceIdr
          : maxPriceIdr as int?,
    );
  }

  /// Reset seluruh filter termasuk pencarian dan platform.
  FilterState reset() => FilterState.empty();

  /// Hapus hanya filter sekunder yang tampil di bottom sheet (dipakai tombol
  /// `Reset` pada sheet). Pencarian, Persis, dan platform tetap.
  FilterState resetSheetFields() => copyWith(
    stores: const <String>{},
    promoTypes: const <String>{},
    minDiscountPercent: 0,
    minRatingPercent: 0,
    minReviews: 0,
    maxPriceIdr: null,
  );

  /// Jumlah filter sekunder yang aktif (badge tombol `Filter`).
  ///
  /// Parameter [category] dipertahankan untuk kompatibilitas pemanggil lama;
  /// bila diisi, filter khusus item diskon tidak dihitung untuk kategori gratis.
  int sheetActiveCount([PromoCategory? category]) {
    var count = 0;
    final includeSaleOnly = category != PromoCategory.free;
    if (includeSaleOnly && minDiscountPercent > 0) count++;
    if (minRatingPercent > 0) count++;
    if (minReviews > 0) count++;
    if (includeSaleOnly && maxPriceIdr != null) count++;
    if (promoTypes.isNotEmpty) count++;
    if (stores.isNotEmpty) count++;
    return count;
  }

  bool get hasSearch => query.trim().isNotEmpty;
  bool get hasPlatforms => platforms.isNotEmpty;
  bool get hasSelectedTypes => selectedTypes.isNotEmpty;

  /// Apakah ada filter aktif (dasar munculnya tombol `Simpan Filter`).
  bool get isActive =>
      hasSearch ||
      exact ||
      hasPlatforms ||
      hasSelectedTypes ||
      storePlatform != null ||
      stores.isNotEmpty ||
      promoTypes.isNotEmpty ||
      minDiscountPercent > 0 ||
      minRatingPercent > 0 ||
      minReviews > 0 ||
      maxPriceIdr != null;

  bool get isEmpty => !isActive;

  static List<String> _tokens(String text) => RegExp(r'[a-z0-9]+')
      .allMatches(text.toLowerCase())
      .map((match) => match.group(0)!)
      .toList();

  bool matchesQuery(CatalogItem item) {
    final raw = query.trim().toLowerCase();
    if (raw.isEmpty) return true;
    final haystack =
        '${item.title} ${item.store} ${item.platforms.join(' ')} '
        '${item.promoType}'
            .toLowerCase();
    if (!exact) return haystack.contains(raw);
    final words = _tokens(haystack).toSet();
    final wanted = _tokens(raw);
    if (wanted.isEmpty) return true;
    return wanted.every(words.contains);
  }

  bool _matchesCommon(CatalogItem item) {
    if (!matchesQuery(item)) return false;
    if (platforms.isNotEmpty &&
        !item.platforms.any((platform) => platforms.contains(platform))) {
      return false;
    }
    if (storePlatform != null && item.storePlatform != storePlatform) {
      return false;
    }
    if (stores.isNotEmpty && !stores.contains(item.store)) return false;
    if (promoTypes.isNotEmpty && !promoTypes.contains(item.promoType)) {
      return false;
    }
    if (item.category == PromoCategory.sale &&
        minDiscountPercent > 0 &&
        item.discountPercent < minDiscountPercent) {
      return false;
    }
    if (minRatingPercent > 0 &&
        (item.ratingPercent == null ||
            item.ratingPercent! < minRatingPercent)) {
      return false;
    }
    if (minReviews > 0 &&
        (item.reviewCount == null || item.reviewCount! < minReviews)) {
      return false;
    }
    if (maxPriceIdr != null && item.effectivePriceIdr > maxPriceIdr!) {
      return false;
    }
    return true;
  }

  /// Filter lama per kategori (dipertahankan untuk kompatibilitas pengujian
  /// dan pemanggilan data lama).
  bool matches(CatalogItem item, PromoCategory category) {
    if (item.category != category) return false;
    return _matchesCommon(item);
  }

  List<CatalogItem> apply(
    List<CatalogItem> items,
    PromoCategory category,
    SortOption sort,
  ) {
    final result = items
        .where((item) => matches(item, category))
        .toList(growable: false);
    final sorted = result.toList();
    sorted.sort((a, b) => compareItems(a, b, sort));
    return sorted;
  }

  bool _matchesUnifiedKind(CatalogItem item) {
    if (item.isRegularPrice) {
      // Harga normal hanya muncul lewat pencarian pada mode Semua.
      return selectedTypes.isEmpty && hasSearch;
    }
    if (item.category == PromoCategory.free) {
      return selectedTypes.isEmpty ||
          selectedTypes.contains(PromoCategory.free);
    }
    return selectedTypes.isEmpty || selectedTypes.contains(PromoCategory.sale);
  }

  bool matchesUnified(CatalogItem item) =>
      _matchesUnifiedKind(item) && _matchesCommon(item);

  List<CatalogItem> applyUnified(
    List<CatalogItem> items,
    SortOption sort,
  ) {
    final sorted = items
        .where(matchesUnified)
        .toList(growable: false)
        .toList();
    sorted.sort((a, b) => compareItems(a, b, sort));
    return sorted;
  }

  static int compareItems(CatalogItem a, CatalogItem b, SortOption sort) {
    int tie() => a.id.compareTo(b.id);
    switch (sort) {
      case SortOption.newest:
        final byDate = b.startsAtUtc.compareTo(a.startsAtUtc);
        return byDate != 0 ? byDate : tie();
      case SortOption.discountDesc:
        final byDiscount = b.discountPercent.compareTo(a.discountPercent);
        return byDiscount != 0 ? byDiscount : tie();
      case SortOption.priceAsc:
        final byPrice = a.effectivePriceIdr.compareTo(b.effectivePriceIdr);
        return byPrice != 0 ? byPrice : tie();
      case SortOption.priceDesc:
        final byPrice = b.effectivePriceIdr.compareTo(a.effectivePriceIdr);
        return byPrice != 0 ? byPrice : tie();
      case SortOption.endingSoon:
        final aEnd = a.endsAtUtc;
        final bEnd = b.endsAtUtc;
        if (aEnd == null && bEnd == null) return tie();
        if (aEnd == null) return 1;
        if (bEnd == null) return -1;
        final byEnd = aEnd.compareTo(bEnd);
        return byEnd != 0 ? byEnd : tie();
      case SortOption.ratingDesc:
        final aRating = a.ratingPercent;
        final bRating = b.ratingPercent;
        if (aRating == null && bRating == null) return tie();
        if (aRating == null) return 1;
        if (bRating == null) return -1;
        final byRating = bRating.compareTo(aRating);
        return byRating != 0 ? byRating : tie();
      case SortOption.reviewsDesc:
        final aReviews = a.reviewCount ?? -1;
        final bReviews = b.reviewCount ?? -1;
        final byReviews = bReviews.compareTo(aReviews);
        return byReviews != 0 ? byReviews : tie();
      case SortOption.savingsDesc:
        final bySavings = b.savingsIdr.compareTo(a.savingsIdr);
        return bySavings != 0 ? bySavings : tie();
      case SortOption.valueDesc:
        final byValue = b.valueScore.compareTo(a.valueScore);
        return byValue != 0 ? byValue : tie();
      case SortOption.titleAsc:
        final byTitle = a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        );
        return byTitle != 0 ? byTitle : tie();
      case SortOption.titleDesc:
        final byTitle = b.title.toLowerCase().compareTo(
          a.title.toLowerCase(),
        );
        return byTitle != 0 ? byTitle : tie();
      case SortOption.storeAsc:
        final byStore = a.store.toLowerCase().compareTo(
          b.store.toLowerCase(),
        );
        if (byStore != 0) return byStore;
        final byTitle = a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        );
        return byTitle != 0 ? byTitle : tie();
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! FilterState) return false;
    return query == other.query &&
        exact == other.exact &&
        _setEquals(platforms, other.platforms) &&
        _setEquals(stores, other.stores) &&
        _setEquals(promoTypes, other.promoTypes) &&
        _setEquals(selectedTypes.map((type) => type.id).toSet(),
            other.selectedTypes.map((type) => type.id).toSet()) &&
        storePlatform == other.storePlatform &&
        minDiscountPercent == other.minDiscountPercent &&
        minRatingPercent == other.minRatingPercent &&
        minReviews == other.minReviews &&
        maxPriceIdr == other.maxPriceIdr;
  }

  @override
  int get hashCode => Object.hash(
    query,
    exact,
    Object.hashAllUnordered(platforms),
    Object.hashAllUnordered(stores),
    Object.hashAllUnordered(promoTypes),
    Object.hashAllUnordered(selectedTypes),
    storePlatform,
    minDiscountPercent,
    minRatingPercent,
    minReviews,
    maxPriceIdr,
  );

  static bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
}
