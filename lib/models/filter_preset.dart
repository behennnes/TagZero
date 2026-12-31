import 'catalog_item.dart';
import 'filter_state.dart';

/// Preset filter yang disimpan pengguna atau bawaan aplikasi.
///
/// Field JSON: `id`, `name`, `filterState`, `category`, `sortOption`.
class FilterPreset {
  const FilterPreset({
    required this.id,
    required this.name,
    required this.filterState,
    required this.category,
    required this.sortOption,
  });

  final String id;
  final String name;
  final FilterState filterState;
  final PromoCategory category;
  final SortOption sortOption;

  static const String builtinPcFreeId = 'builtin-pc-gratis-resmi';
  static const String builtinSaleRatingId = 'builtin-diskon-75-rating-bagus';

  static const String builtinPcFreeName = 'PC Gratis Resmi';
  static const String builtinSaleRatingName = 'Diskon ≥ 75% Rating Bagus';

  /// Dua preset bawaan yang di-seed sekali saat pertama kali aplikasi dibuka.
  static List<FilterPreset> builtins() => <FilterPreset>[
    FilterPreset(
      id: builtinPcFreeId,
      name: builtinPcFreeName,
      filterState: FilterState(
        platforms: const <String>{'PC'},
        promoTypes: const <String>{'Full Game'},
        selectedTypes: const <PromoCategory>{PromoCategory.free},
      ),
      category: PromoCategory.free,
      sortOption: SortOption.newest,
    ),
    FilterPreset(
      id: builtinSaleRatingId,
      name: builtinSaleRatingName,
      filterState: FilterState(
        platforms: const <String>{'PC'},
        selectedTypes: const <PromoCategory>{PromoCategory.sale},
        minDiscountPercent: 75,
        minRatingPercent: 80,
        minReviews: 50,
      ),
      category: PromoCategory.sale,
      sortOption: SortOption.discountDesc,
    ),
  ];

  FilterPreset copyWith({
    String? id,
    String? name,
    FilterState? filterState,
    PromoCategory? category,
    SortOption? sortOption,
  }) {
    return FilterPreset(
      id: id ?? this.id,
      name: name ?? this.name,
      filterState: filterState ?? this.filterState,
      category: category ?? this.category,
      sortOption: sortOption ?? this.sortOption,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'filterState': filterState.toJson(),
    'category': category.id,
    'sortOption': sortOption.id,
  };

  /// Melempar [FormatException] bila field wajib tidak valid.
  factory FilterPreset.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final category = PromoCategory.tryParse(json['category']);
    final sort = SortOption.tryParse(json['sortOption']);
    final filterJson = json['filterState'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Preset tanpa id yang valid.');
    }
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('Preset tanpa nama yang valid.');
    }
    if (category == null) {
      throw FormatException('Kategori preset tidak dikenal: ${json['category']}');
    }
    if (sort == null) {
      throw FormatException('Urutan preset tidak dikenal: ${json['sortOption']}');
    }
    if (filterJson is! Map) {
      throw const FormatException('filterState preset harus berupa objek.');
    }
    final filterMap = Map<String, dynamic>.from(filterJson);
    var filterState = FilterState.fromJson(filterMap);
    // Preset v1 lama tidak memiliki selectedTypes; tipe chip diambil dari
    // kategori preset agar hasilnya tetap sesuai saat diterapkan.
    if (!filterMap.containsKey('selectedTypes')) {
      filterState = filterState.copyWith(
        selectedTypes: <PromoCategory>{category},
      );
    }
    return FilterPreset(
      id: id,
      name: name.trim(),
      filterState: filterState,
      category: category,
      sortOption: sort,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FilterPreset &&
        other.id == id &&
        other.name == name &&
        other.filterState == filterState &&
        other.category == category &&
        other.sortOption == sortOption;
  }

  @override
  int get hashCode => Object.hash(id, name, filterState, category, sortOption);
}
