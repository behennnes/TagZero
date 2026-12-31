import 'catalog_item.dart';
import 'filter_state.dart';

int? _optionalPositiveInt(Object? raw) {
  if (raw is int) return raw > 0 ? raw : null;
  if (raw is num && raw.isFinite) {
    final value = raw.round();
    return value > 0 ? value : null;
  }
  return null;
}

/// Entri game milik pengguna: wishlist, keranjang, atau koleksi (owned).
///
/// Disimpan sebagai snapshot promo agar tetap terbaca meski katalog berubah.
class UserGameEntry {
  UserGameEntry({
    required this.itemId,
    required this.title,
    required this.store,
    required this.platforms,
    required this.promoType,
    required this.category,
    required this.targetUrl,
    required this.normalPriceIdr,
    required this.salePriceIdr,
    required this.addedAtUtc,
    required this.updatedAtUtc,
    this.steamAppId,
  });

  factory UserGameEntry.fromCatalogItem(
    CatalogItem item, {
    required DateTime nowUtc,
    DateTime? addedAtUtc,
  }) {
    return UserGameEntry(
      itemId: item.id,
      title: item.title,
      store: item.store,
      platforms: List<String>.unmodifiable(item.platforms),
      promoType: item.promoType,
      category: item.category,
      targetUrl: item.targetUrl,
      normalPriceIdr: item.normalPriceIdr,
      salePriceIdr: item.salePriceIdr,
      addedAtUtc: addedAtUtc ?? nowUtc,
      updatedAtUtc: nowUtc,
      steamAppId: item.steamAppId,
    );
  }

  final String itemId;
  final String title;
  final String store;
  final List<String> platforms;
  final String promoType;
  final PromoCategory category;
  final String targetUrl;
  final int normalPriceIdr;
  final int salePriceIdr;
  final DateTime addedAtUtc;
  final DateTime updatedAtUtc;
  final int? steamAppId;

  int get effectivePriceIdr => salePriceIdr < 0 ? 0 : salePriceIdr;

  int get discountPercent {
    if (normalPriceIdr <= 0) return 0;
    if (salePriceIdr <= 0) return 100;
    if (salePriceIdr >= normalPriceIdr) return 0;
    return ((normalPriceIdr - salePriceIdr) * 100 / normalPriceIdr)
        .round()
        .clamp(0, 100);
  }

  UserGameEntry copyWith({DateTime? updatedAtUtc}) => UserGameEntry(
    itemId: itemId,
    title: title,
    store: store,
    platforms: platforms,
    promoType: promoType,
    category: category,
    targetUrl: targetUrl,
    normalPriceIdr: normalPriceIdr,
    salePriceIdr: salePriceIdr,
    addedAtUtc: addedAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    steamAppId: steamAppId,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'itemId': itemId,
    'title': title,
    'store': store,
    'platforms': platforms,
    'promoType': promoType,
    'category': category.id,
    'targetUrl': targetUrl,
    'normalPriceIdr': normalPriceIdr,
    'salePriceIdr': salePriceIdr,
    'addedAtUtc': addedAtUtc.toUtc().toIso8601String(),
    'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
    if (steamAppId != null) 'steamAppId': steamAppId,
  };

  factory UserGameEntry.fromJson(Map<String, dynamic> json) {
    String requireString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Entri game: "$key" tidak valid.');
      }
      return value;
    }

    int requireInt(String key) {
      final value = json[key];
      if (value is int) return value;
      if (value is num) return value.round();
      throw FormatException('Entri game: "$key" harus angka.');
    }

    DateTime requireDate(String key) {
      final raw = json[key];
      final parsed = raw is String ? DateTime.tryParse(raw) : null;
      if (parsed == null) {
        throw FormatException('Entri game: "$key" bukan tanggal ISO-8601.');
      }
      return parsed.toUtc();
    }

    final category = PromoCategory.tryParse(json['category']);
    if (category == null) {
      throw const FormatException('Entri game: kategori tidak dikenal.');
    }
    final rawPlatforms = json['platforms'];
    final platforms = rawPlatforms is List
        ? rawPlatforms.whereType<String>().toList(growable: false)
        : const <String>[];
    final targetUrl = requireString('targetUrl');
    if (!targetUrl.startsWith('https://') && !targetUrl.startsWith('http://')) {
      throw const FormatException('Entri game: targetUrl harus http(s).');
    }
    final store = requireString('store');
    if (!FilterOptions.allStores.contains(store)) {
      throw const FormatException('Entri game: store tidak dikenal.');
    }
    return UserGameEntry(
      itemId: requireString('itemId'),
      title: requireString('title'),
      store: store,
      platforms: List<String>.unmodifiable(platforms),
      promoType:
          (json['promoType'] is String &&
              (json['promoType'] as String).isNotEmpty)
          ? json['promoType'] as String
          : 'Full Game',
      category: category,
      targetUrl: targetUrl,
      normalPriceIdr: requireInt('normalPriceIdr'),
      salePriceIdr: requireInt('salePriceIdr'),
      addedAtUtc: requireDate('addedAtUtc'),
      updatedAtUtc: requireDate('updatedAtUtc'),
      steamAppId: _optionalPositiveInt(json['steamAppId']),
    );
  }
}

/// Metadata akun tertaut yang aman diekspor.
///
/// Sengaja tidak memiliki field token, password, cookie, atau API key.
class LinkedAccount {
  const LinkedAccount({
    required this.id,
    required this.provider,
    required this.label,
    required this.linkedAtUtc,
    required this.updatedAtUtc,
    this.identifier,
    this.note,
  });

  static const List<String> providers = <String>[
    'Steam',
    'Epic Games',
    'GOG',
    'itch.io',
    'Google Play',
    'Manual',
  ];

  /// Provider yang memiliki koneksi resmi dan didukung sinkronisasi API.
  static const List<String> syncProviders = <String>['Steam', 'itch.io'];

  final String id;
  final String provider;
  final String label;

  /// Pengidentifikasi lokal (SteamID64/URL profil/username). Tidak diekspor.
  final String? identifier;

  /// Catatan singkat lokal. Tidak diekspor.
  final String? note;

  final DateTime linkedAtUtc;
  final DateTime updatedAtUtc;

  bool get supportsApiSync => provider == 'Steam' || provider == 'itch.io';

  LinkedAccount copyWith({
    String? provider,
    String? label,
    String? identifier,
    String? note,
    DateTime? updatedAtUtc,
  }) => LinkedAccount(
    id: id,
    provider: provider ?? this.provider,
    label: label ?? this.label,
    identifier: identifier ?? this.identifier,
    note: note ?? this.note,
    linkedAtUtc: linkedAtUtc,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
  );

  /// Proyeksi Backup JSON schema v1. Sengaja tidak memuat identifier, catatan,
  /// atau rahasia apa pun agar format backup tetap kompatibel.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'provider': provider,
    'label': label,
    'linkedAtUtc': linkedAtUtc.toUtc().toIso8601String(),
    'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
  };

  /// Penyimpanan lokal di perangkat; tetap tanpa API key/token/password.
  Map<String, dynamic> toLocalJson() => <String, dynamic>{
    ...toJson(),
    if (identifier != null && identifier!.isNotEmpty) 'identifier': identifier,
    if (note != null && note!.isNotEmpty) 'note': note,
  };

  factory LinkedAccount.fromJson(
    Map<String, dynamic> json, {
    bool includeLocalFields = false,
  }) {
    String requireString(String key) {
      final value = json[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Akun tertaut: "$key" tidak valid.');
      }
      return value.trim();
    }

    DateTime requireDate(String key) {
      final raw = json[key];
      final parsed = raw is String ? DateTime.tryParse(raw) : null;
      if (parsed == null) {
        throw FormatException('Akun tertaut: "$key" bukan tanggal ISO-8601.');
      }
      return parsed.toUtc();
    }

    String? optionalString(String key) {
      final value = json[key];
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final provider = requireString('provider');
    if (!LinkedAccount.providers.contains(provider)) {
      throw const FormatException('Akun tertaut: provider tidak dikenal.');
    }
    return LinkedAccount(
      id: requireString('id'),
      provider: provider,
      label: requireString('label'),
      identifier: includeLocalFields ? optionalString('identifier') : null,
      note: includeLocalFields ? optionalString('note') : null,
      linkedAtUtc: requireDate('linkedAtUtc'),
      updatedAtUtc: requireDate('updatedAtUtc'),
    );
  }
}
