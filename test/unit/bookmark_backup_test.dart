import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/models/bookmark.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/services/backup_codec.dart';
import 'package:tagzero/state/app_controller.dart';

import '../support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

Future<AppController> _newController() async {
  final prefs = await SharedPreferences.getInstance();
  return AppController(
    prefs: prefs,
    catalog: buildSeedCatalog(nowUtc: fixedNow),
    clock: () => fixedNow,
    credentialStore: FakeCredentialStore(),
    nativeBridge: FakeScanNativeBridge(),
  );
}

CatalogItem _item(String id, {String title = 'Game'}) => CatalogItem(
  id: id,
  title: title,
  store: 'Steam',
  platforms: const <String>['PC'],
  promoType: 'Full Game',
  category: PromoCategory.sale,
  description: 'Deskripsi $id',
  targetUrl: 'https://store.steampowered.com/app/$id',
  normalPriceIdr: 100000,
  salePriceIdr: 50000,
  startsAtUtc: fixedNow.subtract(const Duration(days: 1)),
  endsAtUtc: fixedNow.add(const Duration(days: 2)),
  ratingPercent: 90,
  reviewCount: 12,
  imageUrl: 'https://cdn.example.test/$id.jpg',
  steamAppId: 42,
  source: 'CheapShark',
);

BookmarkEntry _bookmark(String id, {String title = 'Game', DateTime? at}) =>
    BookmarkEntry(
      item: _item(id, title: title),
      bookmarkedAtUtc: at ?? fixedNow,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('round-trip backup mempertahankan snapshot lengkap bookmark', () async {
    final controller = await _newController();
    final item = controller.catalog.firstWhere((e) => e.id == 'free-01');
    controller.toggleBookmark(item);

    final encoded = controller.encodeBackup();
    final raw = jsonDecode(encoded) as Map<String, dynamic>;
    expect(raw['schemaVersion'], 1);
    expect(raw.containsKey('bookmarks'), isTrue);
    expect((raw['bookmarks'] as List<dynamic>), hasLength(1));

    final decoded = BackupCodec.decodeBytes(
      fileName: 'backup.json',
      bytes: utf8.encode(encoded),
    );
    expect(decoded.bookmarks, hasLength(1));
    final restored = decoded.bookmarks.single;
    expect(restored.item.id, item.id);
    expect(restored.item.description, item.description);
    expect(restored.item.store, item.store);
    expect(restored.item.endsAtUtc, item.endsAtUtc);
    expect(restored.platform, BookmarkPlatform.epicGames);

    final outcome = await controller.applyBackup(
      decoded,
      BackupApplyMode.replace,
    );
    expect(outcome.bookmarkCount, 1);
    expect(controller.bookmarks.single.item.id, item.id);
    final persisted = jsonDecode(
      (await SharedPreferences.getInstance()).getString(StorageKeys.bookmarks)!,
    ) as List<dynamic>;
    expect(persisted, hasLength(1));
  });

  test(
    'backup schema v1 lama tanpa bookmarks tetap dipulihkan sebagai kosong',
    () async {
      final controller = await _newController();
      controller.toggleBookmark(
        controller.catalog.firstWhere((e) => e.id == 'free-01'),
      );
      final raw = jsonDecode(controller.encodeBackup()) as Map<String, dynamic>;
      raw.remove('bookmarks');
      expect(BackupCodec.requiredTopLevelKeys.contains('bookmarks'), isFalse);

      final legacy = BackupCodec.decodeBytes(
        fileName: 'backup-lama.json',
        bytes: utf8.encode(jsonEncode(raw)),
      );
      expect(legacy.bookmarks, isEmpty);

      final outcome = await controller.applyBackup(
        legacy,
        BackupApplyMode.replace,
      );
      expect(outcome.bookmarkCount, 0);
      expect(controller.bookmarks, isEmpty);
    },
  );

  test('bookmarks dengan format salah ditolak dengan pesan jelas', () async {
    final controller = await _newController();
    final raw = jsonDecode(controller.encodeBackup()) as Map<String, dynamic>;

    final wrongType = Map<String, dynamic>.from(raw)..['bookmarks'] = 'x';
    expect(
      () => BackupCodec.decode(wrongType),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('"bookmarks" harus berupa array'),
        ),
      ),
    );

    final invalidItem = Map<String, dynamic>.from(raw)
      ..['bookmarks'] = <Object>[
        <String, dynamic>{'itemId': 'rusak'},
      ];
    expect(
      () => BackupCodec.decode(invalidItem),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('Data "bookmarks" tidak valid'),
        ),
      ),
    );
  });

  test('Merge bookmark memakai waktu simpan terbaru dan lokal saat seri', () {
    final local = BackupData(
      exportedAtUtc: fixedNow,
      appVersion: AppInfo.version,
      wishlist: const [],
      cart: const [],
      owned: const [],
      bookmarks: <BookmarkEntry>[
        _bookmark('a', title: 'Lokal Lama', at: fixedNow),
        _bookmark('b', title: 'Lokal Menang', at: fixedNow),
        _bookmark('c', title: 'Hanya Lokal', at: fixedNow),
      ],
      linkedAccounts: const [],
      filters: <PromoCategory, FilterState>{
        for (final category in PromoCategory.values)
          category: FilterState.empty(),
      },
      sorts: <PromoCategory, SortOption>{
        for (final category in PromoCategory.values)
          category: SortOption.defaultFor(category),
      },
      presets: const [],
    );
    final incoming = BackupData(
      exportedAtUtc: fixedNow,
      appVersion: AppInfo.version,
      wishlist: const [],
      cart: const [],
      owned: const [],
      bookmarks: <BookmarkEntry>[
        _bookmark(
          'a',
          title: 'Backup Baru',
          at: fixedNow.add(const Duration(minutes: 1)),
        ),
        _bookmark('b', title: 'Backup Seri', at: fixedNow),
        _bookmark('d', title: 'Hanya Backup', at: fixedNow),
      ],
      linkedAccounts: const [],
      filters: <PromoCategory, FilterState>{
        for (final category in PromoCategory.values)
          category: FilterState.empty(),
      },
      sorts: <PromoCategory, SortOption>{
        for (final category in PromoCategory.values)
          category: SortOption.defaultFor(category),
      },
      presets: const [],
    );

    final merged = BackupCodec.merge(local, incoming);
    expect(
      merged.bookmarks.map((entry) => '${entry.item.id}:${entry.item.title}'),
      <String>[
        'a:Backup Baru',
        'b:Lokal Menang',
        'c:Hanya Lokal',
        'd:Hanya Backup',
      ],
    );
  });
}
