import 'dart:convert';

import '../models/bookmark.dart';
import '../models/catalog_item.dart';
import '../models/filter_preset.dart';
import '../models/filter_state.dart';
import '../models/user_models.dart';

/// Kesalahan validasi backup yang ditampilkan apa adanya ke pengguna.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum BackupApplyMode { merge, replace }

/// Isi backup JSON schema v1.
///
/// Tidak ada field rahasia (API key, token, password) di model ini.
class BackupData {
  BackupData({
    required this.exportedAtUtc,
    required this.appVersion,
    required List<UserGameEntry> wishlist,
    required List<UserGameEntry> cart,
    required List<UserGameEntry> owned,
    List<BookmarkEntry> bookmarks = const <BookmarkEntry>[],
    required List<LinkedAccount> linkedAccounts,
    required Map<PromoCategory, FilterState> filters,
    required Map<PromoCategory, SortOption> sorts,
    required List<FilterPreset> presets,
  }) : wishlist = List<UserGameEntry>.unmodifiable(wishlist),
       cart = List<UserGameEntry>.unmodifiable(cart),
       owned = List<UserGameEntry>.unmodifiable(owned),
       bookmarks = List<BookmarkEntry>.unmodifiable(bookmarks),
       linkedAccounts = List<LinkedAccount>.unmodifiable(linkedAccounts),
       filters = Map<PromoCategory, FilterState>.unmodifiable(
         <PromoCategory, FilterState>{
           for (final category in PromoCategory.values)
             category: filters[category] ?? FilterState.empty(),
         },
       ),
       sorts = Map<PromoCategory, SortOption>.unmodifiable(
         <PromoCategory, SortOption>{
           for (final category in PromoCategory.values)
             category: sorts[category] ?? SortOption.defaultFor(category),
         },
       ),
       presets = List<FilterPreset>.unmodifiable(presets);

  final DateTime exportedAtUtc;
  final String appVersion;
  final List<UserGameEntry> wishlist;
  final List<UserGameEntry> cart;
  final List<UserGameEntry> owned;
  final List<BookmarkEntry> bookmarks;
  final List<LinkedAccount> linkedAccounts;
  final Map<PromoCategory, FilterState> filters;
  final Map<PromoCategory, SortOption> sorts;
  final List<FilterPreset> presets;

  int get totalEntries => wishlist.length + cart.length + owned.length;
  int get totalBookmarks => bookmarks.length;
  int get totalPresets => presets.length;
  int get totalAccounts => linkedAccounts.length;
}

abstract final class BackupCodec {
  static const int schemaVersion = 1;
  static const int maxBytes = 2 * 1024 * 1024;
  static const String fileExtension = '.json';
  static const List<String> topLevelKeys = <String>[
    'schemaVersion',
    'exportedAtUtc',
    'appVersion',
    'wishlist',
    'cart',
    'owned',
    'bookmarks',
    'linkedAccounts',
    'filterState',
    'savedPresets',
  ];

  /// Field yang wajib ada. `bookmarks` sengaja tidak termasuk agar berkas
  /// schema v1 lama tetap dapat dipulihkan sebagai daftar kosong.
  static const List<String> requiredTopLevelKeys = <String>[
    'schemaVersion',
    'exportedAtUtc',
    'appVersion',
    'wishlist',
    'cart',
    'owned',
    'linkedAccounts',
    'filterState',
    'savedPresets',
  ];

  static Map<String, dynamic> toMap(BackupData data) {
    return <String, dynamic>{
      'schemaVersion': schemaVersion,
      'exportedAtUtc': data.exportedAtUtc.toUtc().toIso8601String(),
      'appVersion': data.appVersion,
      'wishlist': data.wishlist.map((entry) => entry.toJson()).toList(),
      'cart': data.cart.map((entry) => entry.toJson()).toList(),
      'owned': data.owned.map((entry) => entry.toJson()).toList(),
      'bookmarks': data.bookmarks.map((entry) => entry.toJson()).toList(),
      'linkedAccounts': data.linkedAccounts
          .map((account) => account.toJson())
          .toList(),
      'filterState': <String, dynamic>{
        for (final category in PromoCategory.values)
          category.id: <String, dynamic>{
            ...data.filters[category]!.toJson(),
            'sortOption': data.sorts[category]!.id,
          },
      },
      'savedPresets': data.presets.map((preset) => preset.toJson()).toList(),
    };
  }

  static String encode(BackupData data) {
    return const JsonEncoder.withIndent('  ').convert(toMap(data));
  }

  static BackupData decodeBytes({
    required String fileName,
    required List<int> bytes,
    int? reportedSize,
  }) {
    final baseName = fileName
        .replaceAll('\\', '/')
        .split('/')
        .last
        .trim()
        .toLowerCase();
    if (!baseName.endsWith(fileExtension)) {
      throw const BackupException('Berkas backup harus berekstensi .json.');
    }
    final effectiveSize = reportedSize != null && reportedSize > bytes.length
        ? reportedSize
        : bytes.length;
    if (effectiveSize > maxBytes || bytes.length > maxBytes) {
      throw const BackupException('Berkas backup melebihi batas 2 MB.');
    }
    if (bytes.isEmpty) {
      throw const BackupException('Berkas backup kosong.');
    }
    final String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      throw const BackupException('Berkas backup bukan teks UTF-8 yang valid.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw const BackupException('Isi berkas bukan JSON yang valid.');
    }
    if (decoded is! Map) {
      throw const BackupException('Struktur backup harus berupa objek JSON.');
    }
    return decode(Map<String, dynamic>.from(decoded));
  }

  static BackupData decode(Map<String, dynamic> json) {
    for (final key in requiredTopLevelKeys) {
      if (!json.containsKey(key)) {
        throw BackupException('Backup tidak memiliki field wajib "$key".');
      }
    }
    final version = json['schemaVersion'];
    if (version is! int || version != schemaVersion) {
      throw BackupException(
        'Versi skema backup tidak didukung: $version (didukung: $schemaVersion).',
      );
    }
    final exportedRaw = json['exportedAtUtc'];
    final exportedAt = exportedRaw is String
        ? DateTime.tryParse(exportedRaw)
        : null;
    if (exportedAt == null) {
      throw const BackupException(
        'Field "exportedAtUtc" bukan tanggal ISO-8601.',
      );
    }
    final appVersion = json['appVersion'];
    if (appVersion is! String || appVersion.trim().isEmpty) {
      throw const BackupException('Field "appVersion" tidak valid.');
    }

    List<Map<String, dynamic>> readObjectList(String key) {
      final raw = json[key];
      if (raw is! List) {
        throw BackupException('Field "$key" harus berupa array.');
      }
      final result = <Map<String, dynamic>>[];
      for (final item in raw) {
        if (item is! Map) {
          throw BackupException('Setiap isi "$key" harus berupa objek.');
        }
        result.add(Map<String, dynamic>.from(item));
      }
      return result;
    }

    List<UserGameEntry> readEntries(String key) {
      final result = <UserGameEntry>[];
      for (final map in readObjectList(key)) {
        try {
          result.add(UserGameEntry.fromJson(map));
        } on FormatException catch (error) {
          throw BackupException('Data "$key" tidak valid: ${error.message}');
        }
      }
      return result;
    }

    List<BookmarkEntry> readBookmarks() {
      if (!json.containsKey('bookmarks')) {
        return const <BookmarkEntry>[];
      }
      final result = <BookmarkEntry>[];
      for (final map in readObjectList('bookmarks')) {
        try {
          result.add(BookmarkEntry.fromJson(map));
        } on FormatException catch (error) {
          throw BackupException(
            'Data "bookmarks" tidak valid: ${error.message}',
          );
        }
      }
      return result;
    }

    List<LinkedAccount> readAccounts() {
      final result = <LinkedAccount>[];
      for (final map in readObjectList('linkedAccounts')) {
        try {
          result.add(LinkedAccount.fromJson(map));
        } on FormatException catch (error) {
          throw BackupException(
            'Data akun tertaut tidak valid: ${error.message}',
          );
        }
      }
      return result;
    }

    List<FilterPreset> readPresets() {
      final result = <FilterPreset>[];
      for (final map in readObjectList('savedPresets')) {
        try {
          result.add(FilterPreset.fromJson(map));
        } on FormatException catch (error) {
          throw BackupException('Data preset tidak valid: ${error.message}');
        }
      }
      return result;
    }

    final rawFilterState = json['filterState'];
    if (rawFilterState is! Map) {
      throw const BackupException('Field "filterState" harus berupa objek.');
    }
    final filterMap = Map<String, dynamic>.from(rawFilterState);
    final filters = <PromoCategory, FilterState>{};
    final sorts = <PromoCategory, SortOption>{};
    for (final category in PromoCategory.values) {
      final rawCategory = filterMap[category.id];
      if (rawCategory is! Map) {
        throw BackupException(
          'filterState harus memuat objek "${category.id}" dan "sale".',
        );
      }
      final categoryMap = Map<String, dynamic>.from(rawCategory);
      final rawSort = categoryMap.remove('sortOption');
      if (rawSort != null) {
        final parsedSort = SortOption.tryParse(rawSort);
        if (parsedSort == null) {
          throw BackupException('Urutan filter tidak dikenal: $rawSort');
        }
        sorts[category] = parsedSort;
      } else {
        sorts[category] = SortOption.defaultFor(category);
      }
      filters[category] = FilterState.fromJson(categoryMap);
    }

    return BackupData(
      exportedAtUtc: exportedAt.toUtc(),
      appVersion: appVersion.trim(),
      wishlist: readEntries('wishlist'),
      cart: readEntries('cart'),
      owned: readEntries('owned'),
      bookmarks: readBookmarks(),
      linkedAccounts: readAccounts(),
      filters: filters,
      sorts: sorts,
      presets: readPresets(),
    );
  }

  static BackupData apply(
    BackupData local,
    BackupData incoming,
    BackupApplyMode mode,
  ) {
    switch (mode) {
      case BackupApplyMode.replace:
        return incoming;
      case BackupApplyMode.merge:
        return merge(local, incoming);
    }
  }

  /// Aturan Merge deterministik:
  /// - wishlist/cart/owned: union berdasarkan `itemId`; duplikat memakai
  ///   `updatedAtUtc` terbaru, bila sama (atau tidak lebih baru) entri lokal
  ///   dipertahankan.
  /// - linkedAccounts: union berdasarkan `id`; duplikat selalu memakai entri
  ///   lokal (backup tidak menimpa metadata yang sudah ada).
  /// - savedPresets: union berdasarkan `id`; duplikat selalu memakai preset
  ///   lokal.
  /// - filterState & sortOption: state lokal dipertahankan.
  static BackupData merge(BackupData local, BackupData incoming) {
    return BackupData(
      exportedAtUtc: local.exportedAtUtc,
      appVersion: local.appVersion,
      wishlist: _mergeEntries(local.wishlist, incoming.wishlist),
      cart: _mergeEntries(local.cart, incoming.cart),
      owned: _mergeEntries(local.owned, incoming.owned),
      bookmarks: _mergeBookmarks(local.bookmarks, incoming.bookmarks),
      linkedAccounts: _mergeAccounts(
        local.linkedAccounts,
        incoming.linkedAccounts,
      ),
      filters: local.filters,
      sorts: local.sorts,
      presets: _mergePresets(local.presets, incoming.presets),
    );
  }

  static List<UserGameEntry> _mergeEntries(
    List<UserGameEntry> local,
    List<UserGameEntry> incoming,
  ) {
    final result = List<UserGameEntry>.of(local);
    final indexById = <String, int>{
      for (var i = 0; i < result.length; i++) result[i].itemId: i,
    };
    for (final entry in incoming) {
      final existingIndex = indexById[entry.itemId];
      if (existingIndex == null) {
        indexById[entry.itemId] = result.length;
        result.add(entry);
        continue;
      }
      final existing = result[existingIndex];
      if (entry.updatedAtUtc.toUtc().isAfter(existing.updatedAtUtc.toUtc())) {
        result[existingIndex] = entry;
      }
    }
    return result;
  }

  static List<BookmarkEntry> _mergeBookmarks(
    List<BookmarkEntry> local,
    List<BookmarkEntry> incoming,
  ) {
    final result = List<BookmarkEntry>.of(local);
    final indexById = <String, int>{
      for (var i = 0; i < result.length; i++) result[i].item.id: i,
    };
    for (final entry in incoming) {
      final existingIndex = indexById[entry.item.id];
      if (existingIndex == null) {
        indexById[entry.item.id] = result.length;
        result.add(entry);
        continue;
      }
      final existing = result[existingIndex];
      if (entry.bookmarkedAtUtc.toUtc().isAfter(
        existing.bookmarkedAtUtc.toUtc(),
      )) {
        result[existingIndex] = entry;
      }
    }
    return result;
  }

  static List<LinkedAccount> _mergeAccounts(
    List<LinkedAccount> local,
    List<LinkedAccount> incoming,
  ) {
    final result = List<LinkedAccount>.of(local);
    final seen = local.map((account) => account.id).toSet();
    for (final account in incoming) {
      if (seen.add(account.id)) result.add(account);
    }
    return result;
  }

  static List<FilterPreset> _mergePresets(
    List<FilterPreset> local,
    List<FilterPreset> incoming,
  ) {
    final result = List<FilterPreset>.of(local);
    final seen = local.map((preset) => preset.id).toSet();
    for (final preset in incoming) {
      if (seen.add(preset.id)) result.add(preset);
    }
    return result;
  }
}
