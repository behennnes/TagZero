import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_preset.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/backup_codec.dart';

UserGameEntry _entry(String id, DateTime updated, {String? title}) {
  return UserGameEntry(
    itemId: id,
    title: title ?? 'Game $id',
    store: 'Steam',
    platforms: const <String>['PC'],
    promoType: 'Full Game',
    category: PromoCategory.sale,
    targetUrl: 'https://store.steampowered.com/search/?term=$id',
    normalPriceIdr: 100000,
    salePriceIdr: 50000,
    addedAtUtc: updated.subtract(const Duration(hours: 1)),
    updatedAtUtc: updated,
  );
}

LinkedAccount _account(
  String id,
  String label, {
  String provider = 'Steam',
  DateTime? at,
}) {
  final when = at ?? DateTime.utc(2026, 12, 20, 1);
  return LinkedAccount(
    id: id,
    provider: provider,
    label: label,
    linkedAtUtc: when,
    updatedAtUtc: when,
  );
}

FilterPreset _preset(
  String id,
  String name, {
  PromoCategory category = PromoCategory.free,
  SortOption sort = SortOption.newest,
  FilterState? filter,
}) {
  return FilterPreset(
    id: id,
    name: name,
    filterState: filter ?? FilterState.empty(),
    category: category,
    sortOption: sort,
  );
}

BackupData _backup({
  required List<UserGameEntry> wishlist,
  List<UserGameEntry> cart = const <UserGameEntry>[],
  List<UserGameEntry> owned = const <UserGameEntry>[],
  List<LinkedAccount> accounts = const <LinkedAccount>[],
  List<FilterPreset> presets = const <FilterPreset>[],
  Map<PromoCategory, FilterState>? filters,
  Map<PromoCategory, SortOption>? sorts,
  DateTime? exportedAt,
}) {
  return BackupData(
    exportedAtUtc: exportedAt ?? DateTime.utc(2026, 12, 28, 3),
    appVersion: AppInfo.version,
    wishlist: wishlist,
    cart: cart,
    owned: owned,
    linkedAccounts: accounts,
    filters:
        filters ??
        <PromoCategory, FilterState>{
          PromoCategory.free: FilterState.empty(),
          PromoCategory.sale: FilterState.empty(),
        },
    sorts:
        sorts ??
        <PromoCategory, SortOption>{
          PromoCategory.free: SortOption.newest,
          PromoCategory.sale: SortOption.discountDesc,
        },
    presets: presets,
  );
}

void main() {
  final baseTime = DateTime.utc(2026, 12, 28, 3);

  group('Skema & roundtrip', () {
    test('encode menghasilkan schema v1 lengkap dan appVersion sinkron', () {
      final data = _backup(
        wishlist: <UserGameEntry>[
          _entry('free-01', baseTime),
          _entry('sale-01', baseTime.add(const Duration(minutes: 1))),
        ],
        cart: <UserGameEntry>[_entry('sale-02', baseTime)],
        owned: <UserGameEntry>[_entry('sale-03', baseTime)],
        accounts: <LinkedAccount>[
          _account('acc-1', 'Akun utama', at: baseTime),
        ],
        presets: <FilterPreset>[
          _preset(
            'preset-1',
            'Murah',
            category: PromoCategory.sale,
            sort: SortOption.priceAsc,
            filter: FilterState(
              platforms: const <String>{'PC'},
              minDiscountPercent: 50,
              maxPriceIdr: 100000,
            ),
          ),
        ],
        filters: <PromoCategory, FilterState>{
          PromoCategory.free: FilterState(
            query: 'epic',
            platforms: const <String>{'PC'},
          ),
          PromoCategory.sale: FilterState(minDiscountPercent: 75),
        },
        sorts: <PromoCategory, SortOption>{
          PromoCategory.free: SortOption.endingSoon,
          PromoCategory.sale: SortOption.priceAsc,
        },
      );

      final encoded = BackupCodec.encode(data);
      final map = jsonDecode(encoded) as Map<String, dynamic>;
      expect(map.keys.toSet(), BackupCodec.topLevelKeys.toSet());
      expect(map['schemaVersion'], BackupCodec.schemaVersion);
      expect(map['schemaVersion'], 1);
      expect(map['appVersion'], AppInfo.version);
      expect(map['exportedAtUtc'], baseTime.toIso8601String());
      expect(
        (map['filterState'] as Map<String, dynamic>)['free']['sortOption'],
        'segeraBerakhir',
      );

      final decoded = BackupCodec.decode(map);
      expect(decoded.exportedAtUtc, baseTime);
      expect(decoded.appVersion, AppInfo.version);
      expect(
        decoded.wishlist.map((e) => e.itemId),
        <String>['free-01', 'sale-01'],
      );
      expect(decoded.cart.single.itemId, 'sale-02');
      expect(decoded.owned.single.itemId, 'sale-03');
      expect(decoded.linkedAccounts.single.label, 'Akun utama');
      expect(decoded.presets.single, data.presets.single);
      expect(decoded.filters[PromoCategory.free], data.filters[PromoCategory.free]);
      expect(decoded.filters[PromoCategory.sale], data.filters[PromoCategory.sale]);
      expect(decoded.sorts[PromoCategory.free], SortOption.endingSoon);
      expect(decoded.sorts[PromoCategory.sale], SortOption.priceAsc);
    });

    test('appVersion di kode sama dengan versi di pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([^\s#]+)',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull);
      expect(match!.group(1), AppInfo.version);
    });

    test('field rahasia tidak pernah ikut diekspor atau dipertahankan', () {
      final data = _backup(
        wishlist: <UserGameEntry>[_entry('sale-01', baseTime)],
        accounts: <LinkedAccount>[_account('acc-1', 'Akun utama')],
      );
      final clean = BackupCodec.encode(data);
      for (final forbidden in <String>[
        'token',
        'apiKey',
        'api_key',
        'password',
        'secret',
        'cookie',
        'authorization',
      ]) {
        expect(clean.toLowerCase(), isNot(contains(forbidden.toLowerCase())));
      }

      // Backup berbahaya dengan field rahasia tambahan: decoder mengabaikannya.
      final map = jsonDecode(clean) as Map<String, dynamic>;
      map['apiKey'] = 'RAHASIA-API';
      map['tokens'] = <String, dynamic>{'steam': 'RAHASIA-TOKEN'};
      (map['linkedAccounts'] as List<dynamic>).first['accessToken'] =
          'RAHASIA-AKSES';
      (map['linkedAccounts'] as List<dynamic>).first['password'] =
          'RAHASIA-PASSWORD';
      (map['wishlist'] as List<dynamic>).first['refreshToken'] =
          'RAHASIA-REFRESH';

      final decoded = BackupCodec.decode(map);
      final reencoded = BackupCodec.encode(decoded);
      expect(reencoded, isNot(contains('RAHASIA')));
      expect(reencoded.toLowerCase(), isNot(contains('accesstoken')));
      expect(reencoded.toLowerCase(), isNot(contains('refreshtoken')));
      expect(reencoded.toLowerCase(), isNot(contains('password')));
      expect(decoded.linkedAccounts.single.toJson().keys.toSet(), <String>{
        'id',
        'provider',
        'label',
        'linkedAtUtc',
        'updatedAtUtc',
      });
    });
  });

  group('Validasi berkas & skema', () {
    Map<String, dynamic> validMap() =>
        jsonDecode(
              BackupCodec.encode(
                _backup(
                  wishlist: <UserGameEntry>[_entry('sale-01', baseTime)],
                  accounts: <LinkedAccount>[_account('acc-1', 'Akun')],
                  presets: <FilterPreset>[_preset('preset-1', 'Preset')],
                ),
              ),
            )
            as Map<String, dynamic>;

    test('decodeBytes menerima JSON valid dengan ekstensi .json/.JSON', () {
      final bytes = utf8.encode(jsonEncode(validMap()));
      final lower = BackupCodec.decodeBytes(
        fileName: 'backup.json',
        bytes: bytes,
      );
      expect(lower.wishlist, hasLength(1));
      final upper = BackupCodec.decodeBytes(
        fileName: '/storage/emulated/0/Download/BACKUP.JSON',
        bytes: bytes,
      );
      expect(upper.appVersion, AppInfo.version);
    });

    test('decodeBytes menolak ekstensi salah, kosong, >2MB, non-UTF8, non-JSON', () {
      final validBytes = utf8.encode(jsonEncode(validMap()));
      expect(
        () => BackupCodec.decodeBytes(fileName: 'backup.txt', bytes: validBytes),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('.json'),
          ),
        ),
      );
      expect(
        () => BackupCodec.decodeBytes(fileName: 'backup.json', bytes: const <int>[]),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', contains('kosong')),
        ),
      );
      expect(
        () => BackupCodec.decodeBytes(
          fileName: 'backup.json',
          bytes: List<int>.filled(BackupCodec.maxBytes + 1, 32),
        ),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', contains('2 MB')),
        ),
      );
      expect(
        () => BackupCodec.decodeBytes(
          fileName: 'backup.json',
          bytes: validBytes,
          reportedSize: BackupCodec.maxBytes + 1,
        ),
        throwsA(isA<BackupException>()),
      );
      expect(
        () => BackupCodec.decodeBytes(
          fileName: 'backup.json',
          bytes: const <int>[0xff, 0xfe, 0xfd],
        ),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', contains('UTF-8')),
        ),
      );
      expect(
        () => BackupCodec.decodeBytes(
          fileName: 'backup.json',
          bytes: utf8.encode('{tidak valid'),
        ),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', contains('JSON')),
        ),
      );
      expect(
        () => BackupCodec.decodeBytes(
          fileName: 'backup.json',
          bytes: utf8.encode('[1, 2, 3]'),
        ),
        throwsA(
          isA<BackupException>().having((e) => e.message, 'message', contains('objek JSON')),
        ),
      );
    });

    test('decode menolak skema/field tidak valid dengan pesan jelas', () {
      void expectError(void Function(Map<String, dynamic>) mutate, String fragment) {
        final map = validMap();
        mutate(map);
        expect(
          () => BackupCodec.decode(map),
          throwsA(
            isA<BackupException>().having(
              (e) => e.message,
              'message',
              contains(fragment),
            ),
          ),
        );
      }

      expectError((map) => map['schemaVersion'] = 2, 'Versi skema');
      expectError((map) => map['schemaVersion'] = '1', 'Versi skema');
      expectError((map) => map.remove('owned'), 'field wajib "owned"');
      expectError((map) => map['wishlist'] = 'x', '"wishlist" harus berupa array');
      expectError((map) => map['exportedAtUtc'] = 'kemarin', 'exportedAtUtc');
      expectError((map) => map['appVersion'] = '  ', 'appVersion');
      expectError((map) => map['filterState'] = <String, dynamic>{}, 'filterState');
      expectError(
        (map) => (map['filterState'] as Map<String, dynamic>)['free']
            ['sortOption'] = 'acak',
        'Urutan filter tidak dikenal',
      );
      expectError(
        (map) => (map['savedPresets'] as List<dynamic>).first
            .remove('sortOption'),
        'Data preset tidak valid',
      );
      expectError(
        (map) => (map['linkedAccounts'] as List<dynamic>).first.remove('id'),
        'Data akun tertaut tidak valid',
      );
      expectError(
        (map) => (map['wishlist'] as List<dynamic>).first['targetUrl'] =
            'javascript:alert(1)',
        'Data "wishlist" tidak valid',
      );
    });

    test('filterState tanpa sortOption memakai urutan default', () {
      final map = validMap();
      (map['filterState'] as Map<String, dynamic>)['free'].remove('sortOption');
      final decoded = BackupCodec.decode(map);
      expect(decoded.sorts[PromoCategory.free], SortOption.newest);
    });
  });

  group('Aturan Merge & Replace', () {
    test('Merge: entri game memakai updatedAtUtc terbaru, tie → lokal', () {
      final local = _backup(
        wishlist: <UserGameEntry>[
          _entry('e1', DateTime.utc(2026, 12, 28, 10), title: 'Lokal Lama'),
          _entry('e2', DateTime.utc(2026, 12, 28, 12), title: 'Lokal Baru'),
          _entry('e3', DateTime.utc(2026, 12, 28, 9), title: 'Hanya Lokal'),
          _entry('e4', DateTime.utc(2026, 12, 28, 10), title: 'Lokal Tie'),
        ],
        cart: <UserGameEntry>[
          _entry('c1', DateTime.utc(2026, 12, 28, 8), title: 'Cart Lama'),
        ],
        owned: <UserGameEntry>[
          _entry('o1', DateTime.utc(2026, 12, 28, 8), title: 'Owned Lokal'),
        ],
      );
      final incoming = _backup(
        wishlist: <UserGameEntry>[
          _entry('e1', DateTime.utc(2026, 12, 28, 11), title: 'Backup Baru'),
          _entry('e2', DateTime.utc(2026, 12, 28, 11), title: 'Backup Lama'),
          _entry('e4', DateTime.utc(2026, 12, 28, 10), title: 'Backup Tie'),
          _entry('e5', DateTime.utc(2026, 12, 28, 7), title: 'Hanya Backup'),
        ],
        cart: <UserGameEntry>[
          _entry('c1', DateTime.utc(2026, 12, 28, 9), title: 'Cart Baru'),
          _entry('c2', DateTime.utc(2026, 12, 28, 9), title: 'Cart Tambahan'),
        ],
        owned: <UserGameEntry>[
          _entry('o2', DateTime.utc(2026, 12, 28, 9), title: 'Owned Backup'),
        ],
      );

      final merged = BackupCodec.merge(local, incoming);
      expect(
        merged.wishlist.map((e) => '${e.itemId}:${e.title}').toList(),
        <String>[
          'e1:Backup Baru',
          'e2:Lokal Baru',
          'e3:Hanya Lokal',
          'e4:Lokal Tie',
          'e5:Hanya Backup',
        ],
      );
      expect(
        merged.cart.map((e) => '${e.itemId}:${e.title}').toList(),
        <String>['c1:Cart Baru', 'c2:Cart Tambahan'],
      );
      expect(
        merged.owned.map((e) => '${e.itemId}:${e.title}').toList(),
        <String>['o1:Owned Lokal', 'o2:Owned Backup'],
      );
    });

    test('Merge: linkedAccounts & savedPresets duplikat id memakai milik lokal', () {
      final local = _backup(
        wishlist: const <UserGameEntry>[],
        accounts: <LinkedAccount>[
          _account('acc-1', 'Lokal', at: DateTime.utc(2026, 12, 1)),
          _account('acc-x', 'Hanya Lokal'),
        ],
        presets: <FilterPreset>[
          _preset('preset-1', 'Preset Lokal', sort: SortOption.newest),
          _preset('preset-x', 'Hanya Lokal'),
        ],
      );
      final incoming = _backup(
        wishlist: const <UserGameEntry>[],
        accounts: <LinkedAccount>[
          _account(
            'acc-1',
            'Backup',
            provider: 'GOG',
            at: DateTime.utc(2026, 12, 27),
          ),
          _account('acc-2', 'Tambahan Backup'),
        ],
        presets: <FilterPreset>[
          _preset('preset-1', 'Preset Backup', sort: SortOption.priceAsc),
          _preset('preset-2', 'Tambahan Backup'),
        ],
      );

      final merged = BackupCodec.merge(local, incoming);
      expect(
        merged.linkedAccounts.map((a) => '${a.id}:${a.label}:${a.provider}'),
        <String>[
          'acc-1:Lokal:Steam',
          'acc-x:Hanya Lokal:Steam',
          'acc-2:Tambahan Backup:Steam',
        ],
      );
      expect(
        merged.presets.map((p) => '${p.id}:${p.name}:${p.sortOption.id}'),
        <String>[
          'preset-1:Preset Lokal:terbaru',
          'preset-x:Hanya Lokal:terbaru',
          'preset-2:Tambahan Backup:terbaru',
        ],
      );
    });

    test('Merge mempertahankan filter & urutan lokal', () {
      final localFilters = <PromoCategory, FilterState>{
        PromoCategory.free: FilterState(platforms: const <String>{'PC'}),
        PromoCategory.sale: FilterState.empty(),
      };
      final localSorts = <PromoCategory, SortOption>{
        PromoCategory.free: SortOption.newest,
        PromoCategory.sale: SortOption.discountDesc,
      };
      final incomingFilters = <PromoCategory, FilterState>{
        PromoCategory.free: FilterState(platforms: const <String>{'Android'}),
        PromoCategory.sale: FilterState(minDiscountPercent: 75),
      };
      final incomingSorts = <PromoCategory, SortOption>{
        PromoCategory.free: SortOption.priceAsc,
        PromoCategory.sale: SortOption.ratingDesc,
      };
      final local = _backup(
        wishlist: const <UserGameEntry>[],
        filters: localFilters,
        sorts: localSorts,
      );
      final incoming = _backup(
        wishlist: const <UserGameEntry>[],
        filters: incomingFilters,
        sorts: incomingSorts,
      );

      final merged = BackupCodec.merge(local, incoming);
      expect(merged.filters[PromoCategory.free], localFilters[PromoCategory.free]);
      expect(merged.filters[PromoCategory.sale], localFilters[PromoCategory.sale]);
      expect(merged.sorts[PromoCategory.free], SortOption.newest);
      expect(merged.sorts[PromoCategory.sale], SortOption.discountDesc);
    });

    test('Replace mengganti seluruh daftar, filter, urutan, dan preset', () {
      final local = _backup(
        wishlist: <UserGameEntry>[_entry('lokal', baseTime)],
        cart: <UserGameEntry>[_entry('cart-lokal', baseTime)],
        accounts: <LinkedAccount>[_account('acc-lokal', 'Lokal')],
        presets: <FilterPreset>[_preset('preset-lokal', 'Lokal')],
      );
      final incoming = _backup(
        wishlist: <UserGameEntry>[_entry('backup', baseTime)],
        owned: <UserGameEntry>[_entry('owned-backup', baseTime)],
        accounts: <LinkedAccount>[_account('acc-backup', 'Backup')],
        presets: <FilterPreset>[_preset('preset-backup', 'Backup')],
        filters: <PromoCategory, FilterState>{
          PromoCategory.free: FilterState(query: 'backup'),
          PromoCategory.sale: FilterState(minDiscountPercent: 75),
        },
        sorts: <PromoCategory, SortOption>{
          PromoCategory.free: SortOption.titleAsc,
          PromoCategory.sale: SortOption.endingSoon,
        },
      );

      final replaced = BackupCodec.apply(local, incoming, BackupApplyMode.replace);
      expect(replaced.wishlist.single.itemId, 'backup');
      expect(replaced.cart, isEmpty);
      expect(replaced.owned.single.itemId, 'owned-backup');
      expect(replaced.linkedAccounts.single.id, 'acc-backup');
      expect(replaced.presets.single.id, 'preset-backup');
      expect(replaced.filters[PromoCategory.free]!.query, 'backup');
      expect(replaced.filters[PromoCategory.sale]!.minDiscountPercent, 75);
      expect(replaced.sorts[PromoCategory.free], SortOption.titleAsc);
      expect(replaced.sorts[PromoCategory.sale], SortOption.endingSoon);

      final merged = BackupCodec.apply(local, incoming, BackupApplyMode.merge);
      expect(merged.wishlist.map((e) => e.itemId), <String>['lokal', 'backup']);
    });
  });
}
