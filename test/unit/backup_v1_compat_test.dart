import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_preset.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/models/store_platform.dart';
import 'package:tagzero/services/backup_codec.dart';

const String _unknownStore = 'Unknown Store';
const String _unknownProvider = 'Unknown Provider';

Map<String, dynamic> _legacyEntry(String id, String title, String store) {
  return <String, dynamic>{
    'itemId': id,
    'title': title,
    'store': store,
    'platforms': <String>['PC'],
    'promoType': 'Full Game',
    'category': 'free',
    'targetUrl': 'https://store.example/$id',
    'normalPriceIdr': 100000,
    'salePriceIdr': 0,
    'addedAtUtc': '2026-12-20T01:00:00.000Z',
    'updatedAtUtc': '2026-12-21T01:00:00.000Z',
  };
}

Map<String, dynamic> _legacyBookmark(String id, String title, String store) {
  return <String, dynamic>{
    ..._legacyEntry(id, title, store),
    'startsAtUtc': '2026-12-20T01:00:00.000Z',
    'bookmarkedAtUtc': '2026-12-22T01:00:00.000Z',
  };
}

Map<String, dynamic> _legacyAccount(
  String id,
  String label,
  String provider,
) {
  return <String, dynamic>{
    'id': id,
    'provider': provider,
    'label': label,
    'linkedAtUtc': '2026-12-20T01:00:00.000Z',
    'updatedAtUtc': '2026-12-21T01:00:00.000Z',
  };
}

Map<String, dynamic> _legacyFilter({String? query, List<String>? stores}) {
  return <String, dynamic>{
    'query': query ?? '',
    'exact': false,
    'platforms': <String>['PC'],
    'stores': stores ?? <String>[_unknownStore],
    'promoTypes': <String>['Full Game'],
    'minDiscountPercent': 0,
    'minRatingPercent': 0,
    'minReviews': 0,
    'maxPriceIdr': null,
  };
}

void main() {
  test('backup schema v1 lama mengabaikan store dan provider tak dikenal tanpa error', () {
    final legacyMap = <String, dynamic>{
      'schemaVersion': 1,
      'exportedAtUtc': '2026-12-28T03:00:00.000Z',
      'appVersion': AppInfo.version,
      'wishlist': <Object?>[],
      'cart': <Object?>[],
      'owned': <Object?>[
        _legacyEntry('legacy-owned', 'Game Toko Lama', _unknownStore),
        _legacyEntry('owned-valid', 'Game Valid', 'Steam'),
      ],
      'bookmarks': <Object?>[
        _legacyBookmark('legacy-bookmark', 'Bookmark Lama', _unknownStore),
        _legacyBookmark('bookmark-valid', 'Bookmark Valid', 'Steam'),
      ],
      'linkedAccounts': <Object?>[
        _legacyAccount('legacy-account', 'Akun Lama', _unknownProvider),
        _legacyAccount('account-valid', 'Akun Steam', 'Steam'),
      ],
      'filterState': <String, dynamic>{
        'free': <String, dynamic>{
          ..._legacyFilter(
            query: 'lama',
            stores: <String>[_unknownStore, 'Steam'],
          ),
          'sortOption': 'terbaru',
        },
        'sale': <String, dynamic>{
          ..._legacyFilter(stores: <String>[_unknownStore]),
          'sortOption': 'diskonTertinggi',
        },
      },
      'savedPresets': <Object?>[
        <String, dynamic>{
          'id': 'preset-lama',
          'name': 'Toko Lama',
          'category': 'free',
          'sortOption': 'terbaru',
          'filterState': _legacyFilter(stores: <String>[_unknownStore]),
        },
      ],
    };

    final decoded = BackupCodec.decode(legacyMap);
    expect(decoded.owned.map((entry) => entry.itemId), <String>['owned-valid']);
    expect(
      decoded.bookmarks.map((entry) => entry.item.id),
      <String>['bookmark-valid'],
    );
    expect(
      decoded.linkedAccounts.map((account) => account.id),
      <String>['account-valid'],
    );
    expect(decoded.bookmarks.single.item.store, 'Steam');
    expect(decoded.bookmarks.single.platform, BookmarkPlatform.steam);
    expect(decoded.catalogFilter.selectedTypes, <PromoCategory>{
      PromoCategory.free,
    });
    expect(decoded.catalogFilter.query, 'lama');
    expect(decoded.catalogFilter.stores, <String>{'Steam'});
    expect(decoded.catalogSort, SortOption.newest);
    expect(decoded.owned.single.store, 'Steam');
    expect(decoded.presets.single.filterState.selectedTypes, <PromoCategory>{
      PromoCategory.free,
    });
    expect(decoded.presets.single.filterState.stores, isEmpty);
    expect(decoded.filters[PromoCategory.sale]!.stores, isEmpty);

    // Ekspor ulang tetap schema v1 dan tidak membawa store/provider tak dikenal.
    final exported = BackupCodec.toMap(
      BackupData(
        exportedAtUtc: decoded.exportedAtUtc,
        appVersion: decoded.appVersion,
        wishlist: decoded.wishlist,
        cart: decoded.cart,
        owned: decoded.owned,
        bookmarks: decoded.bookmarks,
        linkedAccounts: decoded.linkedAccounts,
        filters: decoded.filters,
        sorts: decoded.sorts,
        catalogFilter: decoded.catalogFilter,
        catalogSort: decoded.catalogSort,
        presets: decoded.presets,
      ),
    );
    expect(exported['schemaVersion'], 1);
    final serialized = jsonEncode(exported);
    expect(serialized, isNot(contains(_unknownStore)));
    expect(serialized, isNot(contains(_unknownProvider)));
    final filterState = exported['filterState'] as Map<String, dynamic>;
    expect(filterState.keys, containsAll(<String>['free', 'sale', 'promo']));
    expect((filterState['free'] as Map)['stores'], <String>['Steam']);
    expect((filterState['promo'] as Map)['selectedTypes'], <String>['free']);
    expect(
      (exported['bookmarks'] as List<dynamic>).single['store'],
      'Steam',
    );
    expect(
      (exported['owned'] as List<dynamic>).single['store'],
      'Steam',
    );
    expect(
      (exported['linkedAccounts'] as List<dynamic>).single['provider'],
      'Steam',
    );
    expect(
      (exported['savedPresets'] as List<dynamic>).single['filterState']['stores'],
      isEmpty,
    );

    final roundtrip = BackupCodec.decode(exported);
    expect(roundtrip.owned.single.itemId, 'owned-valid');
    expect(roundtrip.bookmarks.single.item.id, 'bookmark-valid');
    expect(roundtrip.linkedAccounts.single.id, 'account-valid');
    expect(roundtrip.catalogFilter, decoded.catalogFilter);
    expect(roundtrip.presets.single, decoded.presets.single);
  });

  test('backup v1 mempertahankan Google Play di katalog, bookmark, filter, dan akun', () {
    final legacyMap = <String, dynamic>{
      'schemaVersion': 1,
      'exportedAtUtc': '2026-12-28T03:00:00.000Z',
      'appVersion': AppInfo.version,
      'wishlist': <Object?>[],
      'cart': <Object?>[],
      'owned': <Object?>[
        _legacyEntry('owned-play', 'Game Play', 'Google Play'),
      ],
      'bookmarks': <Object?>[
        _legacyBookmark('bookmark-play', 'Bookmark Play', 'Google Play'),
      ],
      'linkedAccounts': <Object?>[
        _legacyAccount('account-play', 'Play lama', 'Google Play'),
      ],
      'filterState': <String, dynamic>{
        'free': <String, dynamic>{
          ..._legacyFilter(stores: <String>['Google Play', 'Steam']),
          'sortOption': 'terbaru',
        },
        'sale': <String, dynamic>{
          ..._legacyFilter(),
          'sortOption': 'diskonTertinggi',
        },
      },
      'savedPresets': <Object?>[],
    };

    final decoded = BackupCodec.decode(legacyMap);
    expect(decoded.owned.single.store, 'Google Play');
    expect(decoded.bookmarks.single.item.store, 'Google Play');
    expect(decoded.bookmarks.single.platform, BookmarkPlatform.googlePlay);
    expect(decoded.linkedAccounts.single.provider, 'Google Play');
    expect(decoded.catalogFilter.stores, <String>{'Google Play', 'Steam'});

    final exported = BackupCodec.toMap(
      BackupData(
        exportedAtUtc: decoded.exportedAtUtc,
        appVersion: decoded.appVersion,
        wishlist: decoded.wishlist,
        cart: decoded.cart,
        owned: decoded.owned,
        bookmarks: decoded.bookmarks,
        linkedAccounts: decoded.linkedAccounts,
        filters: decoded.filters,
        sorts: decoded.sorts,
        catalogFilter: decoded.catalogFilter,
        catalogSort: decoded.catalogSort,
        presets: decoded.presets,
      ),
    );
    final serialized = jsonEncode(exported);
    expect(serialized, contains('Google Play'));
    final roundtrip = BackupCodec.decode(exported);
    expect(roundtrip.owned.single.store, 'Google Play');
    expect(roundtrip.bookmarks.single.item.store, 'Google Play');
    expect(roundtrip.linkedAccounts.single.provider, 'Google Play');
    expect(roundtrip.catalogFilter.stores, <String>{'Google Play', 'Steam'});
  });

  test('blok filter promo baru round-trip dengan chip tipe, toko, dan urutan', () {
    final data = BackupData(
      exportedAtUtc: DateTime.utc(2026, 12, 29, 6),
      appVersion: AppInfo.version,
      wishlist: const [],
      cart: const [],
      owned: const [],
      linkedAccounts: const [],
      filters: <PromoCategory, FilterState>{
        for (final category in PromoCategory.values)
          category: FilterState.empty(),
      },
      sorts: <PromoCategory, SortOption>{
        for (final category in PromoCategory.values)
          category: SortOption.defaultFor(category),
      },
      catalogFilter: FilterState(
        query: 'portal',
        selectedTypes: const <PromoCategory>{PromoCategory.sale},
        storePlatform: BookmarkPlatform.gog,
        minDiscountPercent: 50,
      ),
      catalogSort: SortOption.priceAsc,
      presets: const <FilterPreset>[],
    );

    final map = jsonDecode(BackupCodec.encode(data)) as Map<String, dynamic>;
    final decoded = BackupCodec.decode(map);
    expect(decoded.catalogFilter.query, 'portal');
    expect(decoded.catalogFilter.selectedTypes, <PromoCategory>{
      PromoCategory.sale,
    });
    expect(decoded.catalogFilter.storePlatform, BookmarkPlatform.gog);
    expect(decoded.catalogFilter.minDiscountPercent, 50);
    expect(decoded.catalogSort, SortOption.priceAsc);
  });
}
