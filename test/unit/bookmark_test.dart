import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/models/bookmark.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/state/app_controller.dart';

import '../support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

CatalogItem _legacyUnknownStoreItem() {
  return CatalogItem(
    id: 'legacy-unknown',
    title: 'Game Toko Lama',
    store: 'Unknown Store',
    platforms: const <String>['PC'],
    promoType: 'Full Game',
    category: PromoCategory.free,
    description: 'Data lama dengan toko yang tidak dikenal.',
    targetUrl: 'https://store.example/legacy-unknown',
    normalPriceIdr: 39000,
    salePriceIdr: 0,
    startsAtUtc: fixedNow.subtract(const Duration(days: 3)),
  );
}

Future<AppController> _controller(
  SharedPreferences prefs, {
  List<CatalogItem> extraCatalog = const <CatalogItem>[],
}) {
  return Future<AppController>.value(
    AppController(
      prefs: prefs,
      catalog: <CatalogItem>[
        ...buildSeedCatalog(nowUtc: fixedNow),
        ...extraCatalog,
      ],
      clock: () => fixedNow,
      credentialStore: FakeCredentialStore(),
      nativeBridge: FakeNativeBridge(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'tambah/hapus bookmark tersimpan lokal dan terbaca ulang tanpa jaringan',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final controller = await _controller(prefs);
      final item = controller.catalog.firstWhere((e) => e.id == 'sale-01');

      expect(controller.isBookmarked(item.id), isFalse);
      expect(controller.toggleBookmark(item), isTrue);
      expect(controller.isBookmarked(item.id), isTrue);
      expect(controller.bookmarks.single.item.title, item.title);
      expect(prefs.getString(StorageKeys.bookmarks), isNotNull);

      final reopened = await _controller(prefs);
      expect(reopened.isBookmarked(item.id), isTrue);
      expect(reopened.bookmarks.single.item.description, item.description);
      expect(reopened.bookmarks.single.item.targetUrl, item.targetUrl);

      expect(reopened.toggleBookmark(item), isFalse);
      expect(reopened.bookmarks, isEmpty);
      final reopenedAgain = await _controller(prefs);
      expect(reopenedAgain.bookmarks, isEmpty);
    },
  );

  test('restoreBookmark mengembalikan entri dengan waktu asli', () async {
    final prefs = await SharedPreferences.getInstance();
    final controller = await _controller(prefs);
    final item = controller.catalog.firstWhere((e) => e.id == 'sale-02');
    controller.toggleBookmark(item);
    final saved = controller.bookmarks.single;

    expect(controller.removeBookmark(item.id), isTrue);
    expect(controller.bookmarks, isEmpty);
    controller.restoreBookmark(saved);
    expect(controller.bookmarks.single.bookmarkedAtUtc, saved.bookmarkedAtUtc);
    expect(controller.bookmarks.single.item.id, item.id);
  });

  test('filter platform memetakan nama store dan mempertahankan store lain di Semua', () async {
    final prefs = await SharedPreferences.getInstance();
    final controller = await _controller(
      prefs,
      extraCatalog: <CatalogItem>[_legacyUnknownStoreItem()],
    );
    for (final id in <String>[
      'free-01',
      'free-04',
      'free-05',
      'free-07',
      'free-08',
      'legacy-unknown',
      'free-06',
    ]) {
      controller.toggleBookmark(
        controller.catalog.firstWhere((e) => e.id == id),
      );
    }

    expect(controller.filteredBookmarks, hasLength(7));
    controller.setBookmarkFilter(BookmarkPlatform.epicGames);
    expect(controller.filteredBookmarks.map((e) => e.item.id), <String>[
      'free-01',
    ]);
    controller.setBookmarkFilter(BookmarkPlatform.steam);
    expect(controller.filteredBookmarks.map((e) => e.item.id), <String>[
      'free-07',
    ]);
    // Google Play tetap menjadi chip filter dan memetakan store-nya.
    expect(
      BookmarkPlatform.values.map((p) => p.label),
      contains('Google Play'),
    );
    controller.setBookmarkFilter(BookmarkPlatform.googlePlay);
    expect(controller.filteredBookmarks.map((e) => e.item.id), <String>[
      'free-08',
    ]);
    // Toko tak dikenal tidak menjadi chip filter; datanya tetap di Semua.
    expect(
      BookmarkPlatform.values.map((p) => p.label),
      isNot(contains('Unknown Store')),
    );
    controller.setBookmarkFilter(BookmarkPlatform.itchIo);
    expect(controller.filteredBookmarks.map((e) => e.item.id), <String>[
      'free-05',
    ]);
    controller.setBookmarkFilter(null);
    expect(controller.filteredBookmarks, hasLength(7));
    expect(
      controller.filteredBookmarks.any((e) => e.item.id == 'legacy-unknown'),
      isTrue,
    );

    // Saat dimuat ulang, entri dengan toko tak dikenal diabaikan tanpa error.
    final reopened = await _controller(prefs);
    expect(reopened.bookmarks, hasLength(6));
    expect(
      reopened.bookmarks.any((entry) => entry.item.id == 'legacy-unknown'),
      isFalse,
    );
  });

  test('data bookmark rusak di penyimpanan dilewati tanpa crash', () async {
    final item = buildSeedCatalog(nowUtc: fixedNow).first;
    final valid = BookmarkEntry(item: item, bookmarkedAtUtc: fixedNow).toJson();
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.bookmarks: jsonEncode(<Object>[
        <String, dynamic>{'itemId': 'rusak'},
        valid,
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    final controller = await _controller(prefs);
    expect(controller.bookmarks, hasLength(1));
    expect(controller.bookmarks.single.item.id, item.id);
  });
}
