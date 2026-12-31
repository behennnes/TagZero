import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' show ChangeNotifier, ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../data/seed_catalog.dart';
import '../models/account_sync.dart';
import '../models/app_tab.dart';
import '../models/bookmark.dart';
import '../models/catalog_item.dart';
import '../models/filter_preset.dart';
import '../models/filter_state.dart';
import '../models/owned_game.dart';
import '../models/promo_source.dart';
import '../models/user_models.dart';
import '../services/account_sync_service.dart';
import '../services/api/api_support.dart';
import '../services/api/itch_client.dart';
import '../services/api/steam_client.dart';
import '../services/backup_codec.dart';
import '../services/backup_file_picker.dart';
import '../services/catalog_cache.dart';
import '../services/catalog_repository.dart';
import '../services/link_launcher.dart';
import '../services/native_bridge.dart';
import '../services/owned_library.dart';
import '../services/ownership_matcher.dart';
import '../services/parsers.dart';
import '../services/security/credential_store.dart';

enum CatalogFailureKind { offline, timeout, rateLimited }

/// Status kegagalan katalog yang ditampilkan oleh empty state.
///
/// Pada tahap seed lokal, status ini tidak dibuat otomatis oleh jaringan;
/// disediakan agar UI dan alur `Coba Lagi` siap saat adaptor live ditambahkan
/// dan dapat diuji lewat controller.
class CatalogFailure {
  const CatalogFailure({
    required this.kind,
    required this.message,
    this.retryAfter,
    this.retryAtUtc,
    this.staleCacheAtUtc,
  });

  factory CatalogFailure.offline({DateTime? staleCacheAtUtc}) => CatalogFailure(
    kind: CatalogFailureKind.offline,
    message:
        'Koneksi internet tidak tersedia. Periksa jaringan lalu coba lagi.',
    staleCacheAtUtc: staleCacheAtUtc,
  );

  factory CatalogFailure.timeout({DateTime? staleCacheAtUtc}) => CatalogFailure(
    kind: CatalogFailureKind.timeout,
    message: 'Permintaan katalog melewati batas waktu. Coba lagi sebentar.',
    staleCacheAtUtc: staleCacheAtUtc,
  );

  /// HTTP 429 dengan estimasi dari header `Retry-After`.
  factory CatalogFailure.rateLimited({
    String? retryAfterHeader,
    DateTime? nowUtc,
    DateTime? staleCacheAtUtc,
  }) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final wait = RetryAfterParser.parse(retryAfterHeader, now: now);
    return CatalogFailure(
      kind: CatalogFailureKind.rateLimited,
      message:
          'Batas permintaan ke sumber promo tercapai (HTTP 429). '
          'Tunggu sebentar sebelum mencoba lagi.',
      retryAfter: wait,
      retryAtUtc: wait == null ? null : now.add(wait),
      staleCacheAtUtc: staleCacheAtUtc,
    );
  }

  final CatalogFailureKind kind;
  final String message;
  final Duration? retryAfter;
  final DateTime? retryAtUtc;
  final DateTime? staleCacheAtUtc;
}

class BackupApplyOutcome {
  const BackupApplyOutcome({
    required this.mode,
    required this.wishlistCount,
    required this.cartCount,
    required this.ownedCount,
    required this.bookmarkCount,
    required this.accountCount,
    required this.presetCount,
  });

  final BackupApplyMode mode;
  final int wishlistCount;
  final int cartCount;
  final int ownedCount;
  final int bookmarkCount;
  final int accountCount;
  final int presetCount;
}

/// Sumber kebenaran aplikasi: katalog seed, filter, preset, koleksi pengguna,
/// backup, tema, dan status kegagalan katalog.
class AppController extends ChangeNotifier {
  AppController({
    required this.prefs,
    List<CatalogItem>? catalog,
    DateTime Function()? clock,
    NativeBridge? nativeBridge,
    this.linkLauncher = const LinkLauncher(),
    this.filePicker = const BackupFilePicker(),
    CatalogFailure? initialFailure,
    CatalogRepository? repository,
    CredentialStore? credentialStore,
    AccountSyncService? accountSyncService,
  }) : _clock = clock ?? DateTime.now,
       _nativeBridge = nativeBridge ?? NativeBridge(),
       _failure = initialFailure {
    _credentialStore = credentialStore ?? FlutterSecureStorageCredentialStore();
    _syncService =
        accountSyncService ??
        AccountSyncService(
          credentials: _credentialStore,
          steam: SteamApiClient(http.Client(), clock: _clock),
          itch: ItchApiClient(http.Client(), clock: _clock),
          clock: _clock,
        );
    _repository = repository ?? CatalogRepository(prefs: prefs, clock: _clock);
    _seedCatalog = catalog ?? buildSeedCatalog(nowUtc: _now());
    _rate = _repository.initialRate(nowUtc: _now());
    final cache = _repository.readCache();
    _lastSyncUtc = cache.lastSuccessfulSyncUtc;
    if (catalog != null) {
      _catalog = List<CatalogItem>.of(catalog);
    } else {
      final composed = _composeCatalog(cache, _rate.rate);
      _catalog = composed.items;
      _usingSeedFree = composed.seedFree;
      _usingSeedSale = composed.seedSale;
    }
    _load();
  }

  static Future<AppController> load({
    List<CatalogItem>? catalog,
    DateTime Function()? clock,
    NativeBridge? nativeBridge,
    LinkLauncher linkLauncher = const LinkLauncher(),
    BackupFilePicker filePicker = const BackupFilePicker(),
    CatalogFailure? initialFailure,
    CatalogRepository? repository,
    CredentialStore? credentialStore,
    AccountSyncService? accountSyncService,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final controller = AppController(
      prefs: prefs,
      catalog: catalog,
      clock: clock,
      nativeBridge: nativeBridge,
      linkLauncher: linkLauncher,
      filePicker: filePicker,
      initialFailure: initialFailure,
      repository: repository,
      credentialStore: credentialStore,
      accountSyncService: accountSyncService,
    );
    await controller.initializeCredentials();
    return controller;
  }

  static const int pageSize = 15;

  final SharedPreferences prefs;
  final DateTime Function() _clock;
  final NativeBridge _nativeBridge;
  final LinkLauncher linkLauncher;
  final BackupFilePicker filePicker;

  late final CatalogRepository _repository;
  late final CredentialStore _credentialStore;
  late final AccountSyncService _syncService;
  late List<CatalogItem> _catalog;
  late final List<CatalogItem> _seedCatalog;
  late FxRate _rate;
  DateTime? _lastSyncUtc;
  bool _isRefreshing = false;
  bool _isOffline = false;
  bool _usingSeedFree = false;
  bool _usingSeedSale = false;
  Map<PromoSource, SourceSyncStatus> _sourceStatuses =
      const <PromoSource, SourceSyncStatus>{};
  FilterState _filter = FilterState.empty();
  SortOption _sort = SortOption.unifiedDefault;
  int _page = 0;
  final Map<String, _NormalSearchCacheEntry> _normalSearchCache =
      <String, _NormalSearchCacheEntry>{};
  final Map<String, Future<List<CatalogItem>>> _normalSearchInFlight =
      <String, Future<List<CatalogItem>>>{};
  List<CatalogItem> _normalPriceItems = const <CatalogItem>[];
  bool _isSearchingNormal = false;
  String? _normalSearchError;
  DateTime? _normalSearchCooldownUntil;
  Timer? _searchDebounce;
  _CatalogSearchMode? _searchMode;
  int _searchGeneration = 0;
  static const Duration _searchDebounceDelay = Duration(milliseconds: 300);
  static const Duration _normalSearchCacheTtl = Duration(minutes: 5);
  static const Duration _normalSearchDefaultCooldown = Duration(seconds: 60);
  final Map<String, UserGameEntry> _wishlist = <String, UserGameEntry>{};
  final Map<String, UserGameEntry> _cart = <String, UserGameEntry>{};
  final Map<String, UserGameEntry> _owned = <String, UserGameEntry>{};
  final Map<String, BookmarkEntry> _bookmarks = <String, BookmarkEntry>{};
  BookmarkPlatform? _bookmarkFilter;

  List<FilterPreset> _presets = <FilterPreset>[];
  List<LinkedAccount> _accounts = <LinkedAccount>[];
  final Map<String, AccountSyncRecord> _syncRecords =
      <String, AccountSyncRecord>{};
  final Set<String> _connectedAccounts = <String>{};
  final Set<String> _syncingAccounts = <String>{};
  bool _darkMode = true;
  AppTab _tab = AppTab.promo;
  CatalogFailure? _failure;

  DateTime _now() => _clock().toUtc();

  // ---------------------------------------------------------------------------
  // Muat & simpan
  // ---------------------------------------------------------------------------

  void _load() {
    _darkMode = prefs.getString(StorageKeys.themeMode) != 'light';
    _loadUnifiedFilter();
    _presets = _readPresets();
    _accounts = _readAccounts();
    _readSyncRecords();
    _readEntries(StorageKeys.wishlist, _wishlist);
    _readEntries(StorageKeys.cart, _cart);
    _readEntries(StorageKeys.owned, _owned);
    _readBookmarks();
  }

  ({FilterState? filter, SortOption? sort}) _parseLegacyFilter(
    PromoCategory category,
  ) {
    final key = category == PromoCategory.free
        ? StorageKeys.filterFree
        : StorageKeys.filterSale;
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return (filter: null, sort: null);
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        final sort = SortOption.tryParse(map.remove('sortOption'));
        return (
          filter: FilterState.fromJson(map),
          sort: sort ?? SortOption.defaultFor(category),
        );
      }
    } on Object {
      // Data lokal rusak: kembali ke default tanpa crash.
    }
    return (filter: null, sort: null);
  }

  void _loadUnifiedFilter() {
    final raw = prefs.getString(StorageKeys.filterPromo);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          final sort = SortOption.tryParse(map.remove('sortOption'));
          _filter = FilterState.fromJson(map);
          _sort = sort ?? SortOption.unifiedDefault;
          return;
        }
      } on Object {
        // Data terpadu rusak: lanjut mencoba migrasi format lama.
      }
    }

    final freeKey = prefs.getString(StorageKeys.filterFree);
    final saleKey = prefs.getString(StorageKeys.filterSale);
    final free = _parseLegacyFilter(PromoCategory.free);
    final sale = _parseLegacyFilter(PromoCategory.sale);
    final legacyFree = free.filter;
    final legacySale = sale.filter;
    if (legacyFree != null && legacyFree.isActive) {
      _filter = legacyFree.copyWith(
        selectedTypes: legacyFree.selectedTypes.isEmpty
            ? const <PromoCategory>{PromoCategory.free}
            : legacyFree.selectedTypes,
      );
      _sort = free.sort ?? SortOption.newest;
    } else if (legacySale != null && legacySale.isActive) {
      _filter = legacySale.copyWith(
        selectedTypes: legacySale.selectedTypes.isEmpty
            ? const <PromoCategory>{PromoCategory.sale}
            : legacySale.selectedTypes,
      );
      _sort = sale.sort ?? SortOption.discountDesc;
    } else {
      _filter = FilterState.empty();
      _sort = SortOption.unifiedDefault;
    }
    if (freeKey != null || saleKey != null) {
      _persistFilters();
    }
  }

  List<FilterPreset> _readPresets() {
    final seeded = prefs.getBool(StorageKeys.presetsSeeded) == true;
    if (!seeded) {
      final initial = FilterPreset.builtins();
      _presets = initial;
      prefs.setBool(StorageKeys.presetsSeeded, true);
      _persistPresets();
      return initial;
    }
    final raw = prefs.getString(StorageKeys.presets);
    if (raw == null || raw.isEmpty) return <FilterPreset>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <FilterPreset>[];
      final result = <FilterPreset>[];
      var migrated = false;
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final map = Map<String, dynamic>.from(item);
          final rawFilter = map['filterState'];
          final missingTypes =
              rawFilter is Map && !rawFilter.containsKey('selectedTypes');
          result.add(FilterPreset.fromJson(map));
          if (missingTypes) migrated = true;
        } on FormatException {
          // Lewati preset yang rusak; preset lain tetap dimuat.
        }
      }
      if (migrated) {
        _presets = result;
        _persistPresets();
      }
      return result;
    } on Object {
      return <FilterPreset>[];
    }
  }

  void _readEntries(String key, Map<String, UserGameEntry> target) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final entry = UserGameEntry.fromJson(Map<String, dynamic>.from(item));
          target[entry.itemId] = entry;
        } on FormatException {
          // Lewati entri rusak.
        }
      }
    } on Object {
      // Abaikan data rusak.
    }
  }

  void _readBookmarks() {
    final raw = prefs.getString(StorageKeys.bookmarks);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final entry = BookmarkEntry.fromJson(Map<String, dynamic>.from(item));
          _bookmarks[entry.item.id] = entry;
        } on FormatException {
          // Lewati bookmark rusak; entri lain tetap dimuat.
        }
      }
    } on Object {
      // Abaikan data rusak.
    }
  }

  List<LinkedAccount> _readAccounts() {
    final raw = prefs.getString(StorageKeys.linkedAccounts);
    if (raw == null || raw.isEmpty) return <LinkedAccount>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <LinkedAccount>[];
      final result = <LinkedAccount>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          result.add(
            LinkedAccount.fromJson(
              Map<String, dynamic>.from(item),
              includeLocalFields: true,
            ),
          );
        } on FormatException {
          // Lewati akun rusak.
        }
      }
      return result;
    } on Object {
      return <LinkedAccount>[];
    }
  }

  void _persistFilters() {
    final payload = <String, dynamic>{
      ..._filter.toJson(),
      'sortOption': _sort.id,
    };
    prefs.setString(StorageKeys.filterPromo, jsonEncode(payload));
  }

  void _persistPresets() {
    prefs.setString(
      StorageKeys.presets,
      jsonEncode(_presets.map((preset) => preset.toJson()).toList()),
    );
    prefs.setBool(StorageKeys.presetsSeeded, true);
  }

  void _persistEntries(String key, Map<String, UserGameEntry> entries) {
    final list = _sortedEntries(entries)
        .map((entry) => entry.toJson())
        .toList();
    prefs.setString(key, jsonEncode(list));
  }

  List<BookmarkEntry> _sortedBookmarks([Iterable<BookmarkEntry>? source]) {
    final list = (source ?? _bookmarks.values).toList();
    list.sort((a, b) {
      final bySaved = b.bookmarkedAtUtc.compareTo(a.bookmarkedAtUtc);
      return bySaved != 0 ? bySaved : a.item.id.compareTo(b.item.id);
    });
    return list;
  }

  void _persistBookmarks() {
    prefs.setString(
      StorageKeys.bookmarks,
      jsonEncode(_sortedBookmarks().map((entry) => entry.toJson()).toList()),
    );
  }

  void _readSyncRecords() {
    final raw = prefs.getString(StorageKeys.accountSyncCache);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      for (final entry in decoded.entries) {
        final key = entry.key;
        if (key is! String) continue;
        final record = AccountSyncRecord.tryFromJson(entry.value);
        if (record != null) _syncRecords[key] = record;
      }
    } on Object {
      // Cache rusak diabaikan; akun tetap tampil sebagai lokal/manual.
    }
  }

  void _persistAccounts() {
    prefs.setString(
      StorageKeys.linkedAccounts,
      jsonEncode(_accounts.map((account) => account.toLocalJson()).toList()),
    );
  }

  Future<void> _persistSyncRecords() async {
    await prefs.setString(
      StorageKeys.accountSyncCache,
      jsonEncode(<String, dynamic>{
        for (final entry in _syncRecords.entries)
          entry.key: entry.value.toJson(),
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // Navigasi & tema
  // ---------------------------------------------------------------------------

  AppTab get currentTab => _tab;
  int get tabIndex => _tab.index;
  bool get isDarkMode => _darkMode;
  ThemeMode get themeMode => _darkMode ? ThemeMode.dark : ThemeMode.light;
  CatalogFailure? get failure => _failure;
  List<CatalogItem> get catalog => List<CatalogItem>.unmodifiable(_catalog);
  bool get isRefreshing => _isRefreshing;
  bool get isOffline => _isOffline;
  bool get usingSeedFree => _usingSeedFree;
  bool get usingSeedSale => _usingSeedSale;
  bool get usingAnySeed => _usingSeedFree || _usingSeedSale;
  DateTime? get lastSyncUtc => _lastSyncUtc;
  FxRate get usdIdrRate => _rate;
  List<SourceSyncStatus> get sourceStatuses =>
      List<SourceSyncStatus>.unmodifiable(_sourceStatuses.values);
  SourceSyncStatus? sourceStatus(PromoSource source) => _sourceStatuses[source];

  void setTab(AppTab tab) {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }

  void setDarkMode(bool value) {
    if (_darkMode == value) return;
    _darkMode = value;
    prefs.setString(StorageKeys.themeMode, value ? 'dark' : 'light');
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Filter, sort, halaman
  // ---------------------------------------------------------------------------

  FilterState get currentFilter => _filter;
  SortOption get currentSort => _sort;
  SortOption get defaultSort => SortOption.unifiedDefault;

  int get currentPage => _page;
  bool get hasActiveFilter => _filter.isActive;

  /// `Reset Semua` relevan saat filter aktif atau urutan bukan default.
  bool get hasAnyCatalogAdjustment =>
      _filter.isActive || _sort != defaultSort;

  int get sheetFilterCount => _filter.sheetActiveCount();

  bool get isSearchingNormalPrices =>
      _isSearchingNormal && _searchMode == _CatalogSearchMode.normal;
  bool get isSearchingSalePrices =>
      _isSearchingNormal && _searchMode == _CatalogSearchMode.sale;
  String? get normalPriceSearchError => _normalSearchError;

  List<CatalogItem> get _visibleCatalog {
    if (_normalPriceItems.isEmpty) return _catalog;
    final knownIds = _catalog.map((item) => item.id).toSet();
    final knownTitles = _catalog
        .map(
          (item) =>
              '${item.store.trim().toLowerCase()}|'
              '${normalizeGameTitle(item.title)}',
        )
        .toSet();
    final extra = <CatalogItem>[];
    for (final item in _normalPriceItems) {
      if (knownIds.contains(item.id)) continue;
      final titleKey =
          '${item.store.trim().toLowerCase()}|'
          '${normalizeGameTitle(item.title)}';
      if (knownTitles.contains(titleKey)) continue;
      knownIds.add(item.id);
      knownTitles.add(titleKey);
      extra.add(item);
    }
    if (extra.isEmpty) return _catalog;
    return <CatalogItem>[..._catalog, ...extra];
  }

  List<CatalogItem> get filteredItems =>
      _filter.applyUnified(_visibleCatalog, _sort);

  int get totalFiltered => filteredItems.length;

  int get totalPages {
    final total = totalFiltered;
    if (total == 0) return 1;
    return (total / pageSize).ceil();
  }

  int get safePage {
    final pages = totalPages;
    if (_page >= pages) return pages - 1;
    if (_page < 0) return 0;
    return _page;
  }

  List<CatalogItem> get pagedItems {
    if (_failure != null) return const <CatalogItem>[];
    final items = filteredItems;
    if (items.isEmpty) return const <CatalogItem>[];
    final start = safePage * pageSize;
    if (start >= items.length) return const <CatalogItem>[];
    final end = (start + pageSize).clamp(0, items.length);
    return items.sublist(start, end);
  }

  List<CatalogItem> get currentTabItems => pagedItems;

  void _setFilter(FilterState next, {bool resetPage = true}) {
    final previous = _filter;
    _filter = next;
    if (resetPage) _page = 0;
    _persistFilters();
    _handleSearchStateChange(previous, next);
    notifyListeners();
  }

  void setQuery(String query) => _setFilter(_filter.copyWith(query: query));

  void setExact(bool exact) => _setFilter(_filter.copyWith(exact: exact));

  /// Chip tipe promo: Semua (pilihan kosong), Gratis, Diskon, atau keduanya.
  void clearPromoTypes() {
    if (_filter.selectedTypes.isEmpty) return;
    _setFilter(_filter.copyWith(selectedTypes: const <PromoCategory>{}));
  }

  void togglePromoType(PromoCategory type) {
    final next = Set<PromoCategory>.of(_filter.selectedTypes);
    if (!next.remove(type)) next.add(type);
    _setFilter(_filter.copyWith(selectedTypes: next));
  }

  void setStorePlatform(BookmarkPlatform? platform) {
    if (_filter.storePlatform == platform) return;
    _setFilter(_filter.copyWith(storePlatform: platform));
  }

  void togglePlatform(String platform) {
    final next = Set<String>.of(_filter.platforms);
    if (!next.remove(platform)) next.add(platform);
    _setFilter(_filter.copyWith(platforms: next));
  }

  /// Terapkan hasil bottom sheet filter untuk tab aktif.
  void applyFilterState(FilterState filter) => _setFilter(filter);

  void setSort(SortOption sort) {
    if (_sort == sort) return;
    _sort = sort;
    _page = 0;
    _persistFilters();
    notifyListeners();
  }

  /// Reset filter (termasuk pencarian & platform) dan kembalikan urutan default.
  void resetAll() {
    final changed =
        _filter.isActive || _sort != defaultSort || _page != 0;
    final previous = _filter;
    _filter = FilterState.empty();
    _sort = defaultSort;
    _page = 0;
    _handleSearchStateChange(previous, _filter);
    if (changed) {
      _persistFilters();
      notifyListeners();
    }
  }

  void setPage(int page) {
    final next = page.clamp(0, totalPages - 1);
    if (_page == next) return;
    _page = next;
    notifyListeners();
  }

  void nextPage() => setPage(safePage + 1);
  void previousPage() => setPage(safePage - 1);

  // ---------------------------------------------------------------------------
  // Pencarian harga normal CheapShark
  // ---------------------------------------------------------------------------

  _CatalogSearchMode? _searchModeFor(FilterState filter) {
    if (filter.query.trim().isEmpty) return null;
    if (filter.selectedTypes.isEmpty) return _CatalogSearchMode.normal;
    if (filter.selectedTypes.contains(PromoCategory.sale)) {
      return _CatalogSearchMode.sale;
    }
    return null;
  }

  String _searchCacheKey(_CatalogSearchMode mode, String query) =>
      '${mode.name}:${query.toLowerCase()}';

  bool _matchesActiveSearch(_CatalogSearchMode mode, String query) {
    return _searchModeFor(_filter) == mode && _filter.query.trim() == query;
  }

  void _clearSearchState() {
    _searchDebounce?.cancel();
    _searchGeneration++;
    _normalPriceItems = const <CatalogItem>[];
    _isSearchingNormal = false;
    _normalSearchError = null;
    _searchMode = null;
  }

  void _handleSearchStateChange(FilterState previous, FilterState next) {
    final previousQuery = previous.query.trim();
    final nextQuery = next.query.trim();
    final nextMode = _searchModeFor(next);
    if (nextMode == null) {
      _clearSearchState();
      return;
    }
    final previousMode = _searchModeFor(previous);
    final queryChanged = previousQuery != nextQuery;
    final modeChanged = previousMode != nextMode;
    if (!queryChanged && !modeChanged) return;

    _searchDebounce?.cancel();
    _normalPriceItems = const <CatalogItem>[];
    _normalSearchError = null;
    _isSearchingNormal = false;
    _searchMode = nextMode;
    final generation = ++_searchGeneration;
    final key = _searchCacheKey(nextMode, nextQuery);
    final cached = _normalSearchCache[key];
    if (cached != null && !cached.isExpired(_now())) {
      _normalPriceItems = cached.items;
      _isSearchingNormal = false;
      return;
    }
    _isSearchingNormal = true;
    _searchDebounce = Timer(_searchDebounceDelay, () {
      unawaited(_loadCatalogSearch(nextMode, nextQuery, generation));
    });
  }

  void _restartNormalSearch() {
    _searchGeneration++;
    _searchDebounce?.cancel();
    _normalPriceItems = const <CatalogItem>[];
    _normalSearchError = null;
    _isSearchingNormal = false;
    final query = _filter.query.trim();
    final mode = _searchModeFor(_filter);
    if (mode == null) {
      _searchMode = null;
      return;
    }
    final key = _searchCacheKey(mode, query);
    _normalSearchCache.remove(key);
    final generation = _searchGeneration;
    _searchMode = mode;
    _isSearchingNormal = true;
    _searchDebounce = Timer(_searchDebounceDelay, () {
      unawaited(_loadCatalogSearch(mode, query, generation));
    });
  }

  Future<List<CatalogItem>> _fetchCatalogSearch(
    _CatalogSearchMode mode,
    String key,
    String query,
  ) {
    final existing = _normalSearchInFlight[key];
    if (existing != null) return existing;
    late Future<List<CatalogItem>> future;
    final request = mode == _CatalogSearchMode.normal
        ? _repository.searchNormalPriceCatalog(query, usdToIdr: _rate.rate)
        : _repository.searchSaleCatalog(query, usdToIdr: _rate.rate);
    future = request.whenComplete(() {
      if (identical(_normalSearchInFlight[key], future)) {
        _normalSearchInFlight.remove(key);
      }
    });
    _normalSearchInFlight[key] = future;
    return future;
  }

  Future<void> _loadCatalogSearch(
    _CatalogSearchMode mode,
    String query,
    int generation,
  ) async {
    if (generation != _searchGeneration) return;
    if (!_matchesActiveSearch(mode, query)) return;
    final key = _searchCacheKey(mode, query);
    final now = _now();
    final cached = _normalSearchCache[key];
    if (cached != null && !cached.isExpired(now)) {
      _normalPriceItems = cached.items;
      _isSearchingNormal = false;
      _normalSearchError = null;
      notifyListeners();
      return;
    }
    final cooldownUntil = _normalSearchCooldownUntil;
    if (cooldownUntil != null && now.isBefore(cooldownUntil)) {
      _normalPriceItems = const <CatalogItem>[];
      _isSearchingNormal = false;
      _normalSearchError = mode == _CatalogSearchMode.normal
          ? 'Pencarian harga normal sedang dibatasi. Coba lagi nanti.'
          : 'Pencarian promo diskon sedang dibatasi. Coba lagi nanti.';
      notifyListeners();
      return;
    }
    _isSearchingNormal = true;
    _normalSearchError = null;
    notifyListeners();
    try {
      final items = await _fetchCatalogSearch(mode, key, query);
      final fetchedAt = _now();
      _normalSearchCache[key] = _NormalSearchCacheEntry(
        items: items,
        fetchedAtUtc: fetchedAt,
      );
      if (generation != _searchGeneration) return;
      if (!_matchesActiveSearch(mode, query)) return;
      _normalPriceItems = items;
      _isSearchingNormal = false;
      _normalSearchError = null;
    } on ApiException catch (error) {
      if (error.kind == ApiFailureKind.rateLimited) {
        _normalSearchCooldownUntil = _now().add(
          error.retryAfter ?? _normalSearchDefaultCooldown,
        );
      }
      if (generation != _searchGeneration) return;
      _normalPriceItems = const <CatalogItem>[];
      _isSearchingNormal = false;
      _normalSearchError = error.kind == ApiFailureKind.rateLimited
          ? (mode == _CatalogSearchMode.normal
                ? 'Pencarian harga normal sedang dibatasi. Coba lagi nanti.'
                : 'Pencarian promo diskon sedang dibatasi. Coba lagi nanti.')
          : (mode == _CatalogSearchMode.normal
                ? 'Harga normal tidak dapat dimuat saat ini.'
                : 'Promo diskon tidak dapat dimuat saat ini.');
    } on Object {
      if (generation != _searchGeneration) return;
      _normalPriceItems = const <CatalogItem>[];
      _isSearchingNormal = false;
      _normalSearchError = mode == _CatalogSearchMode.normal
          ? 'Harga normal tidak dapat dimuat saat ini.'
          : 'Promo diskon tidak dapat dimuat saat ini.';
    } finally {
      if (generation == _searchGeneration) notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Preset
  // ---------------------------------------------------------------------------

  List<FilterPreset> get presets => List<FilterPreset>.unmodifiable(_presets);

  FilterPreset? presetById(String id) {
    for (final preset in _presets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  /// Simpan filter tab aktif sebagai preset pengguna.
  FilterPreset savePreset(String rawName) {
    final name = rawName.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(rawName, 'name', 'Nama preset wajib diisi');
    }
    var id = 'preset-${_now().microsecondsSinceEpoch}';
    var suffix = 1;
    while (presetById(id) != null) {
      id = 'preset-${_now().microsecondsSinceEpoch}-${suffix++}';
    }
    final preset = FilterPreset(
      id: id,
      name: name,
      filterState: _filter,
      category: _legacyCategoryFor(_filter),
      sortOption: _sort,
    );
    _presets = <FilterPreset>[..._presets, preset];
    _persistPresets();
    notifyListeners();
    return preset;
  }

  PromoCategory _legacyCategoryFor(FilterState filter) {
    if (filter.selectedTypes.length == 1 &&
        filter.selectedTypes.contains(PromoCategory.sale)) {
      return PromoCategory.sale;
    }
    return PromoCategory.free;
  }

  /// Terapkan preset: pindah ke tab Promo, set filter terpadu, urutan, dan
  /// halaman 0.
  void applyPreset(String id) {
    final preset = presetById(id);
    if (preset == null) return;
    final previous = _filter;
    _tab = AppTab.promo;
    _filter = preset.filterState;
    _sort = preset.sortOption;
    _page = 0;
    _persistFilters();
    _handleSearchStateChange(previous, _filter);
    notifyListeners();
  }

  /// Hapus preset. Flag `presetsSeeded` tetap `true`, sehingga preset bawaan
  /// yang dihapus tidak muncul kembali saat aplikasi dibuka ulang.
  bool deletePreset(String id) {
    final before = _presets.length;
    _presets = _presets.where((preset) => preset.id != id).toList();
    if (_presets.length == before) return false;
    _persistPresets();
    notifyListeners();
    return true;
  }

  // ---------------------------------------------------------------------------
  // Wishlist, keranjang, koleksi, akun tertaut
  // ---------------------------------------------------------------------------

  static List<UserGameEntry> _sortedEntries(
    Map<String, UserGameEntry> entries,
  ) {
    final list = entries.values.toList();
    list.sort((a, b) {
      final byUpdated = b.updatedAtUtc.compareTo(a.updatedAtUtc);
      return byUpdated != 0 ? byUpdated : a.itemId.compareTo(b.itemId);
    });
    return list;
  }

  List<UserGameEntry> get wishlist => _sortedEntries(_wishlist);
  List<UserGameEntry> get cart => _sortedEntries(_cart);
  List<UserGameEntry> get owned => _sortedEntries(_owned);
  List<LinkedAccount> get linkedAccounts =>
      List<LinkedAccount>.unmodifiable(_accounts);

  List<BookmarkEntry> get bookmarks => _sortedBookmarks();

  BookmarkPlatform? get bookmarkFilter => _bookmarkFilter;

  List<BookmarkEntry> get filteredBookmarks {
    final filter = _bookmarkFilter;
    return _sortedBookmarks(
      filter == null
          ? null
          : _bookmarks.values.where((entry) => entry.platform == filter),
    );
  }

  int get bookmarkCount => _bookmarks.length;

  /// Gabungan library hasil sinkronisasi resmi dan koleksi manual.
  List<OwnedGame> get ownedLibrary => buildOwnedGameLibrary(
    libraryRecords: _syncRecords.values,
    manualEntries: _sortedEntries(_owned),
  );

  List<OwnedGame> get filteredOwnedLibrary {
    final filter = _bookmarkFilter;
    final all = ownedLibrary;
    if (filter == null) return all;
    return all
        .where((game) => game.platform == filter)
        .toList(growable: false);
  }

  bool isBookmarked(String itemId) => _bookmarks.containsKey(itemId);

  void setBookmarkFilter(BookmarkPlatform? platform) {
    if (platform == _bookmarkFilter) return;
    _bookmarkFilter = platform;
    notifyListeners();
  }

  bool toggleBookmark(CatalogItem item) {
    final bool nowPresent;
    if (_bookmarks.remove(item.id) != null) {
      nowPresent = false;
    } else {
      _bookmarks[item.id] = BookmarkEntry(item: item, bookmarkedAtUtc: _now());
      nowPresent = true;
    }
    _persistBookmarks();
    notifyListeners();
    return nowPresent;
  }

  bool removeBookmark(String itemId) {
    if (_bookmarks.remove(itemId) == null) return false;
    _persistBookmarks();
    notifyListeners();
    return true;
  }

  /// Memulihkan bookmark yang baru dihapus, termasuk urutan waktu aslinya.
  void restoreBookmark(BookmarkEntry entry) {
    if (_bookmarks.containsKey(entry.item.id)) return;
    _bookmarks[entry.item.id] = entry;
    _persistBookmarks();
    notifyListeners();
  }

  bool isInWishlist(String itemId) => _wishlist.containsKey(itemId);
  bool isInCart(String itemId) => _cart.containsKey(itemId);
  bool isOwned(String itemId) => _owned.containsKey(itemId);

  bool _toggleEntry(
    Map<String, UserGameEntry> target,
    CatalogItem item,
    String storageKey,
  ) {
    final bool nowPresent;
    if (target.containsKey(item.id)) {
      target.remove(item.id);
      nowPresent = false;
    } else {
      target[item.id] = UserGameEntry.fromCatalogItem(item, nowUtc: _now());
      nowPresent = true;
    }
    _persistEntries(storageKey, target);
    notifyListeners();
    return nowPresent;
  }

  bool toggleWishlist(CatalogItem item) =>
      _toggleEntry(_wishlist, item, StorageKeys.wishlist);

  bool toggleCart(CatalogItem item) =>
      _toggleEntry(_cart, item, StorageKeys.cart);

  bool toggleOwned(CatalogItem item) =>
      _toggleEntry(_owned, item, StorageKeys.owned);

  bool removeWishlistItem(String itemId) =>
      _removeEntry(_wishlist, itemId, StorageKeys.wishlist);

  bool removeCartItem(String itemId) =>
      _removeEntry(_cart, itemId, StorageKeys.cart);

  /// Menghapus entri koleksi manual dan mengembalikan snapshot untuk Urungkan.
  UserGameEntry? removeOwnedEntry(String itemId) {
    final removed = _owned.remove(itemId);
    if (removed == null) return null;
    _persistEntries(StorageKeys.owned, _owned);
    notifyListeners();
    return removed;
  }

  bool removeOwnedItem(String itemId) => removeOwnedEntry(itemId) != null;

  /// Memulihkan entri koleksi manual yang baru dihapus.
  void restoreOwned(UserGameEntry entry) {
    if (_owned.containsKey(entry.itemId)) return;
    _owned[entry.itemId] = entry;
    _persistEntries(StorageKeys.owned, _owned);
    notifyListeners();
  }

  bool _removeEntry(
    Map<String, UserGameEntry> target,
    String itemId,
    String storageKey,
  ) {
    if (target.remove(itemId) == null) return false;
    _persistEntries(storageKey, target);
    notifyListeners();
    return true;
  }

  String? _optionalText(String? raw) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> initializeCredentials() async {
    final connected = <String>{};
    for (final account in _accounts) {
      try {
        if (await _credentialStore.hasCredential(account.id)) {
          connected.add(account.id);
        }
      } on Object {
        // Plugin tidak tersedia (mis. test): anggap belum terhubung.
      }
    }
    _connectedAccounts
      ..clear()
      ..addAll(connected);
    notifyListeners();
  }

  LinkedAccount addLinkedAccount({
    required String provider,
    required String label,
    String? identifier,
    String? note,
  }) {
    final now = _now();
    final safeProvider = LinkedAccount.providers.contains(provider)
        ? provider
        : 'Manual';
    final safeLabel = label.trim().isEmpty ? safeProvider : label.trim();
    var id = 'acc-${now.microsecondsSinceEpoch}';
    var suffix = 1;
    while (_accounts.any((account) => account.id == id)) {
      id = 'acc-${now.microsecondsSinceEpoch}-${suffix++}';
    }
    final account = LinkedAccount(
      id: id,
      provider: safeProvider,
      label: safeLabel,
      identifier: _optionalText(identifier),
      note: _optionalText(note),
      linkedAtUtc: now,
      updatedAtUtc: now,
    );
    _accounts = <LinkedAccount>[..._accounts, account];
    _persistAccounts();
    notifyListeners();
    return account;
  }

  Future<LinkedAccount?> updateLinkedAccount({
    required String id,
    required String provider,
    required String label,
    String? identifier,
    String? note,
  }) async {
    final index = _accounts.indexWhere((account) => account.id == id);
    if (index < 0) return null;
    final old = _accounts[index];
    final safeProvider = LinkedAccount.providers.contains(provider)
        ? provider
        : 'Manual';
    final safeLabel = label.trim().isEmpty ? safeProvider : label.trim();
    final updated = LinkedAccount(
      id: old.id,
      provider: safeProvider,
      label: safeLabel,
      identifier: _optionalText(identifier),
      note: _optionalText(note),
      linkedAtUtc: old.linkedAtUtc,
      updatedAtUtc: _now(),
    );
    if (old.provider != safeProvider) {
      await _purgeAccountSecrets(id);
    }
    _accounts = <LinkedAccount>[..._accounts]..[index] = updated;
    _persistAccounts();
    await _persistSyncRecords();
    notifyListeners();
    return updated;
  }

  Future<void> _purgeAccountSecrets(String id) async {
    _connectedAccounts.remove(id);
    _syncRecords.remove(id);
    try {
      await _credentialStore.delete(id);
    } on Object {
      // Pembersihan tetap dianggap selesai secara lokal.
    }
  }

  Future<bool> removeLinkedAccount(String id) async {
    final before = _accounts.length;
    _accounts = _accounts.where((account) => account.id != id).toList();
    if (_accounts.length == before) return false;
    await _purgeAccountSecrets(id);
    _persistAccounts();
    await _persistSyncRecords();
    notifyListeners();
    return true;
  }

  bool isCredentialConnected(String accountId) =>
      _connectedAccounts.contains(accountId);

  bool isSyncingAccount(String accountId) =>
      _syncingAccounts.contains(accountId);

  AccountSyncRecord? syncRecordFor(String accountId) => _syncRecords[accountId];

  /// Hanya status kehadiran key yang diekspos; nilai rahasia tidak pernah
  /// disimpan di controller.
  Future<void> saveCredential(String accountId, String apiKey) async {
    final account = _accounts.where((item) => item.id == accountId).firstOrNull;
    if (account == null || !account.supportsApiSync) {
      throw const AccountSyncException(
        'Provider ini tidak mendukung kredensial API.',
      );
    }
    final secret = apiKey.trim();
    if (secret.isEmpty) {
      throw const AccountSyncException('API key kosong.');
    }
    await _credentialStore.write(accountId, secret);
    _connectedAccounts.add(accountId);
    _syncRecords.remove(accountId);
    await _persistSyncRecords();
    notifyListeners();
  }

  Future<void> disconnectCredential(String accountId) async {
    await _purgeAccountSecrets(accountId);
    await _persistSyncRecords();
    notifyListeners();
  }

  Future<AccountSyncRecord?> syncAccount(String accountId) async {
    final account = _accounts.where((item) => item.id == accountId).firstOrNull;
    if (account == null) return null;
    if (_syncingAccounts.contains(accountId)) return _syncRecords[accountId];
    if (!account.supportsApiSync || !_connectedAccounts.contains(accountId)) {
      throw const AccountSyncException(
        'API key belum terhubung untuk akun ini.',
      );
    }
    _syncingAccounts.add(accountId);
    notifyListeners();
    try {
      final result = await _syncService.sync(account);
      _syncRecords[accountId] = result;
      await _persistSyncRecords();
      return result;
    } on AccountSyncException catch (error) {
      final previous = _syncRecords[accountId];
      final failed = AccountSyncRecord(
        provider: account.provider,
        status: AccountSyncStatus.failed,
        lastAttemptAtUtc: _now(),
        lastSuccessAtUtc: previous?.lastSuccessAtUtc,
        message: error.message,
        displayName: previous?.displayName,
        username: previous?.username,
        profileUrl: previous?.profileUrl,
        avatarUrl: previous?.avatarUrl,
        ownedCount: previous?.ownedCount,
        totalPlaytimeMinutes: previous?.totalPlaytimeMinutes,
        games: previous?.games ?? const <SyncedGame>[],
        truncated: previous?.truncated ?? false,
      );
      _syncRecords[accountId] = failed;
      await _persistSyncRecords();
      return failed;
    } finally {
      _syncingAccounts.remove(accountId);
      notifyListeners();
    }
  }

  OwnershipMatch? ownershipFor(CatalogItem item) => matchOwnedCatalogItem(
    item: item,
    manualOwnedIds: _owned.keys.toSet(),
    libraryRecords: _syncRecords.values,
  );

  // ---------------------------------------------------------------------------
  // Backup & restore
  // ---------------------------------------------------------------------------

  BackupData buildBackupData() {
    final legacyBase = _filter.copyWith(
      selectedTypes: const <PromoCategory>{},
    );
    final includeFree =
        _filter.selectedTypes.isEmpty ||
        _filter.selectedTypes.contains(PromoCategory.free);
    final includeSale =
        _filter.selectedTypes.isEmpty ||
        _filter.selectedTypes.contains(PromoCategory.sale);
    final legacySorts = <PromoCategory, SortOption>{
      PromoCategory.free: includeFree
          ? _sort
          : SortOption.defaultFor(PromoCategory.free),
      PromoCategory.sale: includeSale
          ? _sort
          : SortOption.defaultFor(PromoCategory.sale),
    };
    return BackupData(
      exportedAtUtc: _now(),
      appVersion: AppInfo.version,
      wishlist: wishlist,
      cart: cart,
      owned: owned,
      bookmarks: bookmarks,
      linkedAccounts: linkedAccounts,
      filters: <PromoCategory, FilterState>{
        PromoCategory.free: includeFree
            ? legacyBase
            : FilterState.empty(),
        PromoCategory.sale: includeSale
            ? legacyBase
            : FilterState.empty(),
      },
      sorts: legacySorts,
      catalogFilter: _filter,
      catalogSort: _sort,
      presets: List<FilterPreset>.of(_presets),
    );
  }

  String encodeBackup() => BackupCodec.encode(buildBackupData());

  /// Nama berkas aman: hanya huruf kecil, angka, dan tanda hubung.
  String buildBackupFileName() {
    final wib = _now().add(const Duration(hours: 7));
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${wib.year}${two(wib.month)}${two(wib.day)}-'
        '${two(wib.hour)}${two(wib.minute)}${two(wib.second)}';
    return 'tagzero-backup-$stamp.json';
  }

  Future<void> exportBackup() {
    return _nativeBridge.shareBackup(
      json: encodeBackup(),
      fileName: buildBackupFileName(),
    );
  }

  /// Pilih berkas dengan `FileType.any`, lalu validasi ekstensi, ukuran 2 MB,
  /// dan isi JSON. Mengembalikan `null` bila dialog dibatalkan.
  Future<BackupData?> pickBackup() async {
    final picked = await filePicker.pick();
    if (picked == null) return null;
    return BackupCodec.decodeBytes(
      fileName: picked.name,
      bytes: picked.bytes,
      reportedSize: picked.size,
    );
  }

  Future<BackupApplyOutcome> applyBackup(
    BackupData incoming,
    BackupApplyMode mode,
  ) async {
    final local = buildBackupData();
    final result = BackupCodec.apply(local, incoming, mode);
    final previousAccountIds = <String>{
      ...local.linkedAccounts.map((account) => account.id),
      ..._connectedAccounts,
      ..._syncRecords.keys,
    };

    _wishlist
      ..clear()
      ..addEntries(result.wishlist.map((e) => MapEntry(e.itemId, e)));
    _cart
      ..clear()
      ..addEntries(result.cart.map((e) => MapEntry(e.itemId, e)));
    _owned
      ..clear()
      ..addEntries(result.owned.map((e) => MapEntry(e.itemId, e)));
    _bookmarks
      ..clear()
      ..addEntries(result.bookmarks.map((e) => MapEntry(e.item.id, e)));
    _accounts = List<LinkedAccount>.of(result.linkedAccounts);
    _presets = List<FilterPreset>.of(result.presets);
    final previousFilter = _filter;
    if (mode == BackupApplyMode.replace) {
      _filter = result.catalogFilter;
      _sort = result.catalogSort;
      _page = 0;
      for (final id in previousAccountIds) {
        await _purgeAccountSecrets(id);
      }
      _syncRecords.clear();
      _connectedAccounts.clear();
    }

    _persistEntries(StorageKeys.wishlist, _wishlist);
    _persistEntries(StorageKeys.cart, _cart);
    _persistEntries(StorageKeys.owned, _owned);
    _persistBookmarks();
    _persistAccounts();
    _persistPresets();
    await _persistSyncRecords();
    if (mode == BackupApplyMode.replace) {
      _persistFilters();
      _restartNormalSearch();
    } else {
      _handleSearchStateChange(previousFilter, _filter);
    }
    notifyListeners();

    return BackupApplyOutcome(
      mode: mode,
      wishlistCount: _wishlist.length,
      cartCount: _cart.length,
      ownedCount: _owned.length,
      bookmarkCount: _bookmarks.length,
      accountCount: _accounts.length,
      presetCount: _presets.length,
    );
  }

  // ---------------------------------------------------------------------------
  // Native & tautan
  // ---------------------------------------------------------------------------

  Future<void> sharePromoText(String text, {String? subject}) =>
      _nativeBridge.shareText(text, subject: subject);

  Future<bool> openExternalUrl(String url) => linkLauncher.openExternal(url);

  // ---------------------------------------------------------------------------
  // Sinkronisasi live, cache, dan status katalog
  // ---------------------------------------------------------------------------

  ({List<CatalogItem> items, bool seedFree, bool seedSale}) _composeCatalog(
    CatalogCacheData cache,
    double usdToIdr,
  ) {
    List<CatalogItem> liveFor(PromoCategory category) {
      return cache
          .itemsForCategory(category)
          .map((promo) => promo.toCatalogItem(usdToIdr: usdToIdr))
          .toList(growable: false);
    }

    final freeLive = liveFor(PromoCategory.free);
    final saleLive = liveFor(PromoCategory.sale);
    final freeAuthoritative = cache.hasAuthoritativeCategory(
      PromoCategory.free,
    );
    final saleAuthoritative = cache.hasAuthoritativeCategory(
      PromoCategory.sale,
    );
    final useSeedFree = !freeAuthoritative;
    final useSeedSale = !saleAuthoritative;
    final freeItems = useSeedFree
        ? _seedCatalog
              .where((item) => item.category == PromoCategory.free)
              .toList(growable: false)
        : freeLive;
    final saleItems = useSeedSale
        ? _seedCatalog
              .where((item) => item.category == PromoCategory.sale)
              .toList(growable: false)
        : saleLive;
    return (
      items: <CatalogItem>[...freeItems, ...saleItems],
      seedFree: useSeedFree,
      seedSale: useSeedSale,
    );
  }

  /// Refresh manual/pull-to-refresh. Tidak dipanggil otomatis oleh konstruktor
  /// agar widget test tidak pernah menyentuh jaringan.
  Future<void> refreshCatalog() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    notifyListeners();
    try {
      final result = await _repository.refresh();
      final composed = _composeCatalog(result.cache, result.rate.rate);
      _catalog = composed.items;
      _usingSeedFree = composed.seedFree;
      _usingSeedSale = composed.seedSale;
      _rate = result.rate;
      _lastSyncUtc = result.cache.lastSuccessfulSyncUtc;
      _sourceStatuses = result.statuses;
      _isOffline = !result.anyPrimarySuccess;
      _failure = null;
      _page = 0;
      _restartNormalSearch();
    } on Object {
      _isOffline = true;
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  void setFailure(CatalogFailure? failure) {
    if (identical(_failure, failure)) return;
    _failure = failure;
    notifyListeners();
  }

  /// Aksi `Coba Lagi`: pada tahap seed lokal cukup memulihkan katalog lokal.
  void retryCatalog() {
    if (_failure == null) return;
    _failure = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }
}

enum _CatalogSearchMode { normal, sale }

class _NormalSearchCacheEntry {
  const _NormalSearchCacheEntry({
    required this.items,
    required this.fetchedAtUtc,
  });

  final List<CatalogItem> items;
  final DateTime fetchedAtUtc;

  bool isExpired(DateTime nowUtc) {
    final age = nowUtc.difference(fetchedAtUtc);
    return age.isNegative || age >= AppController._normalSearchCacheTtl;
  }
}
