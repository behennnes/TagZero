import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/catalog_item.dart';
import '../models/promo_source.dart';
import 'api/api_support.dart';
import 'api/cheap_shark_client.dart';
import 'api/epic_games_client.dart';
import 'api/frankfurter_client.dart';
import 'api/gamer_power_client.dart';
import 'api/promo_merge.dart';
import 'catalog_cache.dart';

enum SourceSyncState { updated, cached, failed }

class SourceSyncStatus {
  const SourceSyncStatus({
    required this.source,
    required this.state,
    required this.itemCount,
    this.error,
    this.updatedAtUtc,
  });

  final PromoSource source;
  final SourceSyncState state;
  final int itemCount;
  final ApiException? error;
  final DateTime? updatedAtUtc;

  bool get failed => state == SourceSyncState.failed;
}

class CatalogRefreshResult {
  const CatalogRefreshResult({
    required this.cache,
    required this.statuses,
    required this.rate,
    required this.refreshedAtUtc,
    required this.anyPrimarySuccess,
  });

  final CatalogCacheData cache;
  final Map<PromoSource, SourceSyncStatus> statuses;
  final FxRate rate;
  final DateTime refreshedAtUtc;
  final bool anyPrimarySuccess;

  SourceSyncStatus? statusFor(PromoSource source) => statuses[source];
}

/// Orkestrasi API live, cache lokal, kurs, dan penggabungan per sumber.
class CatalogRepository {
  CatalogRepository._(
    this._cacheStore,
    this._gamerPower,
    this._cheapShark,
    this._frankfurter,
    this._epicGames,
    this._clock,
  );

  factory CatalogRepository({
    required SharedPreferences prefs,
    http.Client? httpClient,
    GamerPowerClient? gamerPower,
    CheapSharkClient? cheapShark,
    FrankfurterClient? frankfurter,
    EpicGamesClient? epicGames,
    DateTime Function()? clock,
  }) {
    final client = httpClient ?? http.Client();
    final resolvedClock = clock ?? DateTime.now;
    return CatalogRepository._(
      CatalogCacheStore(prefs),
      gamerPower ??
          GamerPowerClient(
            client,
            clock: resolvedClock,
            timeout: CatalogSyncConfig.requestTimeout,
          ),
      cheapShark ??
          CheapSharkClient(
            client,
            clock: resolvedClock,
            timeout: CatalogSyncConfig.requestTimeout,
          ),
      frankfurter ??
          FrankfurterClient(
            client,
            clock: resolvedClock,
            timeout: CatalogSyncConfig.requestTimeout,
          ),
      epicGames ??
          EpicGamesClient(
            client,
            clock: resolvedClock,
            timeout: CatalogSyncConfig.requestTimeout,
          ),
      resolvedClock,
    );
  }

  final CatalogCacheStore _cacheStore;
  final GamerPowerClient _gamerPower;
  final CheapSharkClient _cheapShark;
  final FrankfurterClient _frankfurter;
  final EpicGamesClient _epicGames;
  final DateTime Function() _clock;

  CatalogCacheData readCache() => _cacheStore.readCatalog();

  /// Kurs untuk tampilan awal tanpa jaringan: cache terakhir atau estimasi.
  FxRate initialRate({DateTime? nowUtc}) {
    final now = (nowUtc ?? _clock()).toUtc();
    final cached = _cacheStore.readRate();
    if (cached == null) {
      return FxRate(
        rate: CatalogSyncConfig.fallbackUsdToIdr,
        updatedAtUtc: now,
        isFallback: true,
      );
    }
    final age = now.difference(cached.updatedAtUtc);
    return FxRate(
      rate: cached.rate,
      updatedAtUtc: cached.updatedAtUtc,
      isStale: age.isNegative || age >= CatalogSyncConfig.rateCacheTtl,
    );
  }

  Future<CatalogRefreshResult> refresh() async {
    final previous = _cacheStore.readCatalog();
    final now = _clock().toUtc();
    final storesCache = _cacheStore.readStores();

    final gamerFuture = _capture(_gamerPower.fetchGiveaways);
    final epicFuture = _capture(_epicGames.fetchFreeGames);
    final cheapFuture = _refreshCheapShark(storesCache, now);
    final rateFuture = _resolveRate(now);
    final gamerResult = await gamerFuture;
    final epicResult = await epicFuture;
    final cheapResult = await cheapFuture;
    final rate = await rateFuture;

    final promos = <PromoSource, List<SourcePromo>>{
      for (final entry in previous.promos.entries)
        entry.key: List<SourcePromo>.of(entry.value),
    };
    final updatedAt = <PromoSource, DateTime>{
      for (final entry in previous.updatedAt.entries) entry.key: entry.value,
    };
    final statuses = <PromoSource, SourceSyncStatus>{};

    void applySource<T>({
      required PromoSource source,
      required _Captured<T> captured,
      required List<SourcePromo>? Function(T? value) readItems,
    }) {
      final value = captured.value;
      if (value != null) {
        final items = readItems(value) ?? const <SourcePromo>[];
        promos[source] = items;
        updatedAt[source] = now;
        statuses[source] = SourceSyncStatus(
          source: source,
          state: SourceSyncState.updated,
          itemCount: items.length,
          updatedAtUtc: now,
        );
        return;
      }
      final hadCache = previous.promos.containsKey(source);
      final count = previous.promos[source]?.length ?? 0;
      statuses[source] = SourceSyncStatus(
        source: source,
        state: hadCache ? SourceSyncState.cached : SourceSyncState.failed,
        itemCount: count,
        error: captured.error,
        updatedAtUtc: previous.updatedAt[source],
      );
    }

    applySource(
      source: PromoSource.gamerPower,
      captured: gamerResult,
      readItems: (value) => value,
    );
    applySource(
      source: PromoSource.epicGames,
      captured: epicResult,
      readItems: (value) => value,
    );
    applySource(
      source: PromoSource.cheapShark,
      captured: cheapResult,
      readItems: (value) => value?.items,
    );

    final merged = dedupeEpicAgainstGamerPower(
      gamerPower: promos[PromoSource.gamerPower] ?? const <SourcePromo>[],
      epicGames: promos[PromoSource.epicGames] ?? const <SourcePromo>[],
    );
    if (promos.containsKey(PromoSource.gamerPower)) {
      promos[PromoSource.gamerPower] = merged.gamerPower;
    }
    if (promos.containsKey(PromoSource.epicGames)) {
      promos[PromoSource.epicGames] = merged.epicGames;
    }
    for (final source in const <PromoSource>[
      PromoSource.gamerPower,
      PromoSource.epicGames,
    ]) {
      final status = statuses[source];
      if (status != null) {
        statuses[source] = SourceSyncStatus(
          source: status.source,
          state: status.state,
          itemCount: promos[source]?.length ?? status.itemCount,
          error: status.error,
          updatedAtUtc: status.updatedAtUtc,
        );
      }
    }

    final gpSuccess = gamerResult.value != null;
    final csSuccess = cheapResult.value != null;
    final anyPrimarySuccess = gpSuccess || csSuccess;
    final cache = CatalogCacheData(
      promos: promos,
      updatedAt: updatedAt,
      lastSuccessfulSyncUtc: anyPrimarySuccess
          ? now
          : previous.lastSuccessfulSyncUtc,
    );
    await _cacheStore.writeCatalog(cache);

    return CatalogRefreshResult(
      cache: cache,
      statuses: statuses,
      rate: rate,
      refreshedAtUtc: now,
      anyPrimarySuccess: anyPrimarySuccess,
    );
  }

  /// Pencarian live judul di CheapShark.
  ///
  /// `onSale: false` dipakai untuk menemukan harga normal, sedangkan
  /// `onSale: true` dipakai saat chip Diskon aktif agar item di luar halaman
  /// awal katalog tetap ditemukan.
  Future<List<SourcePromo>> searchCheapSharkDeals(
    String query, {
    required bool onSale,
  }) async {
    final now = _clock().toUtc();
    var stores = _cacheStore.readStores();
    if (!stores.isFresh(now)) {
      try {
        final fetched = await _cheapShark.fetchStores();
        stores = CachedStores(
          stores: Map<String, String>.unmodifiable(fetched),
          fetchedAtUtc: now,
        );
        await _cacheStore.writeStores(stores);
      } on ApiException {
        // Nama toko lama tetap dipakai; fallback parser memakai nama store
        // dari respons atau "CheapShark" bila belum ada cache.
      }
    }
    final page = await _cheapShark.fetchDeals(
      stores: stores.stores,
      pageNumber: 0,
      pageSize: 30,
      title: query.trim(),
      onSale: onSale,
    );
    return page.items;
  }

  /// Pencarian harga normal (CheapShark `onSale=0`) yang dikonversi ke Rupiah
  /// memakai kurs aktif. Tidak ditulis ke cache katalog utama.
  Future<List<CatalogItem>> searchNormalPriceCatalog(
    String query, {
    required double usdToIdr,
  }) async {
    final promos = await searchCheapSharkDeals(query, onSale: false);
    final result = <CatalogItem>[];
    for (final promo in promos) {
      final item = promo.toCatalogItem(usdToIdr: usdToIdr);
      if (item.isRegularPrice) result.add(item);
    }
    return List<CatalogItem>.unmodifiable(result);
  }

  /// Pencarian promo diskon CheapShark (`onSale=1`) untuk melengkapi katalog
  /// saat chip Diskon aktif. Tidak ditulis ke cache katalog utama.
  Future<List<CatalogItem>> searchSaleCatalog(
    String query, {
    required double usdToIdr,
  }) async {
    final promos = await searchCheapSharkDeals(query, onSale: true);
    final result = <CatalogItem>[];
    for (final promo in promos) {
      final item = promo.toCatalogItem(usdToIdr: usdToIdr);
      if (item.isDiscountPromo) result.add(item);
    }
    return List<CatalogItem>.unmodifiable(result);
  }

  Future<_Captured<CheapSharkDealsPage>> _refreshCheapShark(
    CachedStores storesCache,
    DateTime now,
  ) {
    return _capture(() async {
      var stores = storesCache;
      if (!storesCache.isFresh(now)) {
        try {
          final fetched = await _cheapShark.fetchStores();
          stores = CachedStores(
            stores: Map<String, String>.unmodifiable(fetched),
            fetchedAtUtc: now,
          );
          await _cacheStore.writeStores(stores);
        } on ApiException {
          // Nama toko lama tetap dipakai; kegagalan /stores tidak membatalkan
          // daftar diskon.
        }
      }
      return _cheapShark.fetchDeals(
        stores: stores.stores,
        pageNumber: 0,
        pageSize: 60,
        sortBy: 'Deal Rating',
        desc: true,
      );
    });
  }

  Future<FxRate> _resolveRate(DateTime now) async {
    final cached = _cacheStore.readRate();
    if (cached != null) {
      final age = now.difference(cached.updatedAtUtc);
      if (!age.isNegative && age < CatalogSyncConfig.rateCacheTtl) {
        return FxRate(rate: cached.rate, updatedAtUtc: cached.updatedAtUtc);
      }
    }
    try {
      final fetched = await _frankfurter.fetchUsdIdr();
      final fresh = FxRate(rate: fetched, updatedAtUtc: now);
      await _cacheStore.writeRate(fresh);
      return fresh;
    } on Object {
      if (cached != null) {
        return FxRate(
          rate: cached.rate,
          updatedAtUtc: cached.updatedAtUtc,
          isStale: true,
        );
      }
      return FxRate(
        rate: CatalogSyncConfig.fallbackUsdToIdr,
        updatedAtUtc: now,
        isFallback: true,
      );
    }
  }

  static Future<_Captured<T>> _capture<T>(Future<T> Function() call) async {
    try {
      return _Captured<T>(value: await call(), error: null);
    } on ApiException catch (error) {
      return _Captured<T>(value: null, error: error);
    } on Object {
      return _Captured<T>(
        value: null,
        error: const ApiException(
          ApiFailureKind.invalidResponse,
          'Respons sumber data tidak dapat diproses.',
        ),
      );
    }
  }
}

class _Captured<T> {
  const _Captured({required this.value, required this.error});

  final T? value;
  final ApiException? error;
}
