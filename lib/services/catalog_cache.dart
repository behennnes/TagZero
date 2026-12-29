import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/catalog_item.dart';
import '../models/promo_source.dart';

/// Kurs aktif beserta asal kesegarannya untuk ditampilkan di UI.
class FxRate {
  const FxRate({
    required this.rate,
    required this.updatedAtUtc,
    this.isFallback = false,
    this.isStale = false,
  });

  final double rate;
  final DateTime updatedAtUtc;

  /// True hanya untuk nilai default ketika belum pernah ada cache kurs.
  final bool isFallback;

  /// True bila cache pernah ada tetapi sudah melewati TTL dan gagal diperbarui.
  final bool isStale;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rate': rate,
    'updatedAtUtc': updatedAtUtc.toUtc().toIso8601String(),
  };

  static FxRate? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final rate = raw['rate'];
    final updated = raw['updatedAtUtc'];
    final parsed = updated is String ? DateTime.tryParse(updated) : null;
    if (rate is! num || !rate.isFinite || rate <= 0 || parsed == null) {
      return null;
    }
    return FxRate(rate: rate.toDouble(), updatedAtUtc: parsed.toUtc());
  }
}

class CachedStores {
  const CachedStores({required this.stores, this.fetchedAtUtc});

  final Map<String, String> stores;
  final DateTime? fetchedAtUtc;

  bool isFresh(DateTime nowUtc) {
    final fetched = fetchedAtUtc;
    if (fetched == null || stores.isEmpty) return false;
    final age = nowUtc.difference(fetched);
    return !age.isNegative && age < CatalogSyncConfig.storeCacheTtl;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'stores': stores,
    'fetchedAtUtc': fetchedAtUtc?.toUtc().toIso8601String(),
  };

  static CachedStores? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawStores = raw['stores'];
    if (rawStores is! Map) return null;
    final stores = <String, String>{};
    for (final entry in rawStores.entries) {
      if (entry.key is! String || entry.value is! String) continue;
      final key = (entry.key as String).trim();
      final value = (entry.value as String).trim();
      if (key.isEmpty || value.isEmpty) continue;
      stores[key] = value;
    }
    final rawFetched = raw['fetchedAtUtc'];
    final fetched = rawFetched is String ? DateTime.tryParse(rawFetched) : null;
    return CachedStores(
      stores: Map<String, String>.unmodifiable(stores),
      fetchedAtUtc: fetched?.toUtc(),
    );
  }
}

/// Snapshot katalog live per sumber. Kunci sumber tetap disimpan walau
/// daftarnya kosong agar hasil sukses-kosong tidak jatuh kembali ke seed.
class CatalogCacheData {
  CatalogCacheData({
    Map<PromoSource, List<SourcePromo>> promos =
        const <PromoSource, List<SourcePromo>>{},
    Map<PromoSource, DateTime> updatedAt = const <PromoSource, DateTime>{},
    this.lastSuccessfulSyncUtc,
  }) : promos = Map<PromoSource, List<SourcePromo>>.unmodifiable(
         promos.map(
           (key, value) => MapEntry(key, List<SourcePromo>.unmodifiable(value)),
         ),
       ),
       updatedAt = Map<PromoSource, DateTime>.unmodifiable(updatedAt);

  factory CatalogCacheData.empty() => CatalogCacheData();

  final Map<PromoSource, List<SourcePromo>> promos;
  final Map<PromoSource, DateTime> updatedAt;
  final DateTime? lastSuccessfulSyncUtc;

  bool get isEmpty => promos.isEmpty && updatedAt.isEmpty;

  /// Kategori dianggap punya data otoritatif bila salah satu sumbernya pernah
  /// berhasil disinkronkan, termasuk ketika hasilnya kosong.
  bool hasAuthoritativeCategory(PromoCategory category) {
    return updatedAt.keys.any((source) => source.category == category);
  }

  List<SourcePromo> itemsForCategory(PromoCategory category) {
    final result = <SourcePromo>[];
    for (final entry in promos.entries) {
      if (entry.key.category == category) result.addAll(entry.value);
    }
    return result;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schema': 1,
    'promos': <String, dynamic>{
      for (final entry in promos.entries)
        entry.key.id: entry.value.map((promo) => promo.toJson()).toList(),
    },
    'updatedAt': <String, dynamic>{
      for (final entry in updatedAt.entries)
        entry.key.id: entry.value.toUtc().toIso8601String(),
    },
    'lastSuccessfulSyncUtc': lastSuccessfulSyncUtc?.toUtc().toIso8601String(),
  };

  static CatalogCacheData fromJson(Object? raw) {
    if (raw is! Map) return CatalogCacheData.empty();
    final promos = <PromoSource, List<SourcePromo>>{};
    final rawPromos = raw['promos'];
    if (rawPromos is Map) {
      for (final entry in rawPromos.entries) {
        final source = PromoSource.tryParse(entry.key);
        if (source == null) continue;
        final rawList = entry.value;
        if (rawList is! List) continue;
        final parsed = <SourcePromo>[];
        for (final item in rawList) {
          final promo = SourcePromo.tryFromJson(item);
          if (promo != null && promo.source == source) parsed.add(promo);
        }
        promos[source] = parsed;
      }
    }
    final updatedAt = <PromoSource, DateTime>{};
    final rawUpdated = raw['updatedAt'];
    if (rawUpdated is Map) {
      for (final entry in rawUpdated.entries) {
        final source = PromoSource.tryParse(entry.key);
        final value = entry.value;
        final parsed = value is String ? DateTime.tryParse(value) : null;
        if (source == null || parsed == null) continue;
        updatedAt[source] = parsed.toUtc();
      }
    }
    final rawSync = raw['lastSuccessfulSyncUtc'];
    final lastSync = rawSync is String ? DateTime.tryParse(rawSync) : null;
    return CatalogCacheData(
      promos: promos,
      updatedAt: updatedAt,
      lastSuccessfulSyncUtc: lastSync?.toUtc(),
    );
  }
}

/// Penyimpanan lokal memakai [SharedPreferences] yang sudah tersedia.
///
/// Snapshot dibatasi satu halaman CheapShark dan daftar promo aktif sehingga
/// ukurannya tetap kecil dan bukan data pengguna yang kritis.
class CatalogCacheStore {
  const CatalogCacheStore(this.prefs);

  final SharedPreferences prefs;

  CatalogCacheData readCatalog() {
    final raw = prefs.getString(StorageKeys.catalogCache);
    if (raw == null || raw.isEmpty) return CatalogCacheData.empty();
    try {
      return CatalogCacheData.fromJson(jsonDecode(raw));
    } on Object {
      return CatalogCacheData.empty();
    }
  }

  Future<void> writeCatalog(CatalogCacheData data) {
    return prefs.setString(StorageKeys.catalogCache, jsonEncode(data.toJson()));
  }

  CachedStores readStores() {
    final raw = prefs.getString(StorageKeys.cheapSharkStores);
    if (raw == null || raw.isEmpty) {
      return const CachedStores(stores: <String, String>{});
    }
    try {
      return CachedStores.tryFromJson(jsonDecode(raw)) ??
          const CachedStores(stores: <String, String>{});
    } on Object {
      return const CachedStores(stores: <String, String>{});
    }
  }

  Future<void> writeStores(CachedStores data) {
    return prefs.setString(
      StorageKeys.cheapSharkStores,
      jsonEncode(data.toJson()),
    );
  }

  FxRate? readRate() {
    final raw = prefs.getString(StorageKeys.exchangeRate);
    if (raw == null || raw.isEmpty) return null;
    try {
      return FxRate.tryFromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  Future<void> writeRate(FxRate data) {
    return prefs.setString(StorageKeys.exchangeRate, jsonEncode(data.toJson()));
  }
}
