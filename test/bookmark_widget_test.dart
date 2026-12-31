import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/main.dart';
import 'package:tagzero/models/account_sync.dart';
import 'package:tagzero/models/bookmark.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/link_launcher.dart';
import 'package:tagzero/state/app_controller.dart';

import 'support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

class _NoopLinkLauncher extends LinkLauncher {
  @override
  Future<bool> openExternal(String url) async => true;
}

Future<AppController> _controller({
  List<CatalogItem> extraCatalog = const <CatalogItem>[],
}) async {
  final prefs = await SharedPreferences.getInstance();
  return AppController(
    prefs: prefs,
    catalog: <CatalogItem>[
      ...buildSeedCatalog(nowUtc: fixedNow),
      ...extraCatalog,
    ],
    clock: () => fixedNow,
    nativeBridge: FakeNativeBridge(),
    linkLauncher: _NoopLinkLauncher(),
    credentialStore: FakeCredentialStore(),
  );
}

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

Future<void> _pump(
  WidgetTester tester,
  AppController controller, {
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(TagZeroApp(controller: controller));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapFilter(WidgetTester tester, String key) async {
  final finder = find.byKey(Key('bookmark-filter-$key'));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}



UserGameEntry _manualEntry({
  required String id,
  required String title,
  required String store,
  int? steamAppId,
}) {
  return UserGameEntry(
    itemId: id,
    title: title,
    store: store,
    platforms: const <String>['PC'],
    promoType: 'Full Game',
    category: PromoCategory.sale,
    targetUrl: 'https://store.example/$id',
    normalPriceIdr: 100000,
    salePriceIdr: 50000,
    addedAtUtc: fixedNow.subtract(const Duration(days: 1)),
    updatedAtUtc: fixedNow,
    steamAppId: steamAppId,
  );
}

Map<String, Object> _ownedPrefs() {
  final steam = AccountSyncRecord(
    provider: 'Steam',
    status: AccountSyncStatus.synced,
    lastAttemptAtUtc: fixedNow,
    lastSuccessAtUtc: fixedNow,
    ownedCount: 1,
    games: const <SyncedGame>[
      SyncedGame(
        id: 'steam-620',
        title: 'Portal 2',
        playtimeMinutes: 120,
        steamAppId: 620,
        url: 'https://store.steampowered.com/app/620/',
      ),
    ],
  );
  final itch = AccountSyncRecord(
    provider: 'itch.io',
    status: AccountSyncStatus.synced,
    lastAttemptAtUtc: fixedNow,
    lastSuccessAtUtc: fixedNow,
    ownedCount: 1,
    games: const <SyncedGame>[
      SyncedGame(id: 'itch-celeste', title: 'Celeste'),
    ],
  );
  final manual = <UserGameEntry>[
    // Duplikat app ID game sync Steam → harus disembunyikan.
    _manualEntry(
      id: 'manual-portal',
      title: 'Portal 2',
      store: 'Steam',
      steamAppId: 620,
    ),
    _manualEntry(id: 'manual-hades', title: 'Hades', store: 'Steam'),
    // Duplikat judul sync itch.io pada platform yang sama.
    _manualEntry(id: 'manual-celeste', title: 'Celeste', store: 'itch.io'),
    // Judul sama tetapi platform berbeda → tetap tampil.
    _manualEntry(
      id: 'manual-hades-epic',
      title: 'Hades',
      store: 'Epic Games Store',
    ),
  ];
  return <String, Object>{
    StorageKeys.accountSyncCache: jsonEncode(<String, dynamic>{
      'acc-steam': steam.toJson(),
      'acc-itch': itch.toJson(),
    }),
    StorageKeys.owned: jsonEncode(
      manual.map((entry) => entry.toJson()).toList(),
    ),
  };
}

Future<void> dismissSnackBarsForTest(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('empat tab rapi di layar sempit dan Bookmark bisa diakses', (
    tester,
  ) async {
    final controller = await _controller();
    await _pump(tester, controller, size: const Size(320, 640));

    expect(find.byKey(const Key('nav-promo')), findsOneWidget);
    expect(find.byKey(const Key('nav-bookmark')), findsOneWidget);
    expect(find.byKey(const Key('nav-akun')), findsOneWidget);
    expect(find.byKey(const Key('nav-pengaturan')), findsOneWidget);
    expect(find.text('Promo'), findsOneWidget);
    expect(find.text('Bookmark'), findsOneWidget);
    expect(find.text('Akun'), findsWidgets);
    expect(find.text('Pengaturan'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('nav-bookmark')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('empty-bookmarks')), findsOneWidget);
    expect(find.byKey(const Key('bookmark-filter-all')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-akun')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-scroll')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-pengaturan')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('settings-scroll')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'bookmark dari Promo tampil dengan badge, hapus cepat, dan Urungkan',
    (tester) async {
      final controller = await _controller();
      await _pump(tester, controller);

      // Tombol Bookmark dan Wishlist memakai ikon yang jelas berbeda.
      final bookmarkButton = find.byKey(const Key('card-bookmark-free-07'));
      await tester.ensureVisible(bookmarkButton);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: bookmarkButton,
          matching: find.byIcon(Icons.bookmark_add_outlined),
        ),
        findsOneWidget,
      );
      final wishlistButton = find.byKey(const Key('card-wishlist-free-07'));
      expect(
        find.descendant(
          of: wishlistButton,
          matching: find.byIcon(Icons.favorite_border_rounded),
        ),
        findsOneWidget,
      );

      await tester.tap(bookmarkButton);
      await tester.pumpAndSettle();
      expect(controller.isBookmarked('free-07'), isTrue);
      expect(find.text('Ditambahkan ke Bookmark.'), findsOneWidget);
      expect(
        find.descendant(
          of: bookmarkButton,
          matching: find.byIcon(Icons.bookmark_remove_outlined),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('nav-bookmark')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bookmark-card-free-07')), findsOneWidget);
      final badge = find.byKey(const Key('bookmark-platform-badge-free-07'));
      expect(badge, findsOneWidget);
      expect(
        find.descendant(of: badge, matching: find.text('Steam')),
        findsOneWidget,
      );

      // Filter platform tanpa isi menampilkan empty state yang rapi.
      await _tapFilter(tester, 'gog');
      expect(find.byKey(const Key('empty-bookmark-filter')), findsOneWidget);
      expect(find.byKey(const Key('bookmark-card-free-07')), findsNothing);
      await tester.tap(find.byKey(const Key('bookmark-empty-reset')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bookmark-card-free-07')), findsOneWidget);

      // Hapus cepat satu tap, lalu pulihkan lewat aksi Urungkan.
      await _tapVisible(
        tester,
        find.byKey(const Key('card-remove-bookmark-free-07')),
      );
      expect(controller.isBookmarked('free-07'), isFalse);
      expect(find.byKey(const Key('empty-bookmarks')), findsOneWidget);
      expect(find.text('Urungkan'), findsOneWidget);
      await tester.tap(find.text('Urungkan'));
      await tester.pumpAndSettle();
      expect(controller.isBookmarked('free-07'), isTrue);
      expect(find.byKey(const Key('bookmark-card-free-07')), findsOneWidget);
      expect(find.byKey(const Key('empty-bookmarks')), findsNothing);
    },
  );

  testWidgets(
    'filter Semua dan setiap platform menampilkan bookmark yang tepat',
    (tester) async {
      final controller = await _controller(
        extraCatalog: <CatalogItem>[_legacyUnknownStoreItem()],
      );
      final ids = <String>[
        'free-01', // Epic Games Store
        'free-04', // GOG
        'free-05', // itch.io
        'free-07', // Steam
        'free-08', // Google Play
        'legacy-unknown', // Toko tak dikenal
        'free-06', // Prime Gaming (store lain)
      ];
      for (final id in ids) {
        controller.toggleBookmark(
          controller.catalog.firstWhere((item) => item.id == id),
        );
      }
      await _pump(tester, controller);
      await tester.tap(find.byKey(const Key('nav-bookmark')));
      await tester.pumpAndSettle();

      expect(controller.filteredBookmarks, hasLength(ids.length));
      expect(find.byKey(const Key('bookmark-card-free-01')), findsOneWidget);
      expect(
        find.byKey(const Key('bookmark-platform-badge-free-01')),
        findsOneWidget,
      );

      const platforms = <BookmarkPlatform, String>{
        BookmarkPlatform.steam: 'free-07',
        BookmarkPlatform.epicGames: 'free-01',
        BookmarkPlatform.gog: 'free-04',
        BookmarkPlatform.itchIo: 'free-05',
        BookmarkPlatform.googlePlay: 'free-08',
      };
      for (final entry in platforms.entries) {
        await _tapFilter(tester, entry.key.name);
        expect(controller.bookmarkFilter, entry.key);
        expect(controller.filteredBookmarks, hasLength(1));
        expect(find.byKey(Key('bookmark-card-${entry.value}')), findsOneWidget);
        expect(
          find.byKey(Key('bookmark-platform-badge-${entry.value}')),
          findsNothing,
        );
      }

      // Store lain tetap muncul di Semua dengan badge nama store aslinya.
      await _tapFilter(tester, 'all');
      expect(controller.bookmarkFilter, isNull);
      expect(controller.filteredBookmarks, hasLength(ids.length));
      await tester.scrollUntilVisible(
        find.byKey(const Key('bookmark-platform-badge-free-06')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('bookmark-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bookmark-platform-badge-free-06')),
        findsOneWidget,
      );
      // Toko tak dikenal tetap tampil di Semua dengan nama store aslinya.
      await tester.scrollUntilVisible(
        find.byKey(const Key('bookmark-card-legacy-unknown')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('bookmark-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bookmark-card-legacy-unknown')),
        findsOneWidget,
      );
      final legacyBadge = find.byKey(
        const Key('bookmark-platform-badge-legacy-unknown'),
      );
      expect(legacyBadge, findsOneWidget);
      expect(
        find.descendant(of: legacyBadge, matching: find.text('Unknown Store')),
        findsOneWidget,
      );
    },
  );

  testWidgets('bookmark tetap aman dan rapi pada kartu lebar 320 px', (
    tester,
  ) async {
    final controller = await _controller();
    controller.toggleBookmark(
      controller.catalog.firstWhere((item) => item.id == 'free-07'),
    );
    await _pump(tester, controller, size: const Size(320, 640));
    await tester.tap(find.byKey(const Key('nav-bookmark')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('card-remove-bookmark-free-07')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mode Dimiliki menggabungkan sync + manual, dedup, filter platform, hapus manual + Urungkan',
    (tester) async {
      SharedPreferences.setMockInitialValues(_ownedPrefs());
      final controller = await _controller();
      expect(
        controller.ownedLibrary.map((game) => game.title).toList(),
        <String>['Portal 2', 'Celeste', 'Hades', 'Hades'],
      );

      await _pump(tester, controller);
      await tester.tap(find.byKey(const Key('nav-bookmark')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bookmark-mode-owned')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('empty-owned-library')), findsNothing);
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Celeste'), findsOneWidget);
      expect(find.text('Hades'), findsNWidgets(2));
      expect(find.text('Lokal'), findsNothing);
      expect(find.text('Sync'), findsNothing);

      // Sync resmi diprioritaskan dan tidak punya tombol hapus.
      const syncPortalCard = Key('owned-card-sync:Steam:620');
      expect(find.byKey(syncPortalCard), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(syncPortalCard),
          matching: find.byKey(const Key('owned-remove-manual-portal')),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const Key('owned-remove-manual-hades')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('owned-remove-manual-hades-epic')),
        findsOneWidget,
      );

      // Badge platform tampil saat filter Semua.
      final portalBadge = find.byKey(
        const Key('owned-platform-badge-sync:Steam:620'),
      );
      expect(portalBadge, findsOneWidget);
      expect(
        find.descendant(of: portalBadge, matching: find.text('Steam')),
        findsOneWidget,
      );
      final itchBadge = find.byKey(
        const Key('owned-platform-badge-sync:itch.io:celeste'),
      );
      expect(itchBadge, findsOneWidget);
      expect(
        find.descendant(of: itchBadge, matching: find.text('itch.io')),
        findsOneWidget,
      );

      // Filter platform menyaring dedup per platform dan menyembunyikan badge.
      await _tapFilter(tester, 'epicGames');
      expect(find.text('Portal 2'), findsNothing);
      expect(find.text('Hades'), findsOneWidget);
      expect(
        find.byKey(const Key('owned-platform-badge-manual:manual-hades-epic')),
        findsNothing,
      );
      await _tapFilter(tester, 'steam');
      expect(find.text('Portal 2'), findsOneWidget);
      expect(find.text('Hades'), findsOneWidget);
      await _tapFilter(tester, 'gog');
      expect(find.byKey(const Key('empty-owned-filter')), findsOneWidget);
      await tester.tap(find.byKey(const Key('owned-empty-reset')));
      await tester.pumpAndSettle();
      expect(find.text('Hades'), findsNWidgets(2));

      // Hapus hanya entri manual, lalu pulihkan lewat Urungkan.
      await _tapVisible(
        tester,
        find.byKey(const Key('owned-remove-manual-hades')),
      );
      expect(
        controller.owned.any((entry) => entry.itemId == 'manual-hades'),
        isFalse,
      );
      expect(find.text('Urungkan'), findsOneWidget);
      await tester.tap(find.text('Urungkan'));
      await tester.pumpAndSettle();
      expect(
        controller.owned.any((entry) => entry.itemId == 'manual-hades'),
        isTrue,
      );
      expect(find.text('Hades'), findsNWidgets(2));
    },
  );

  testWidgets(
    'Tandai/Batalkan Dimiliki di detail dan kartu Bookmark sinkron dengan ownershipFor',
    (tester) async {
      final controller = await _controller();
      await _pump(tester, controller);

      // Buka detail promo yang belum dimiliki.
      await tester.tap(find.text('Starfall Tactics'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail-owned')), findsOneWidget);
      expect(find.text('Tandai Dimiliki'), findsOneWidget);
      expect(controller.ownershipFor(controller.catalog.first), isNull);

      await tester.tap(find.byKey(const Key('detail-owned')));
      await tester.pumpAndSettle();
      expect(controller.isOwned('free-07'), isTrue);
      expect(find.text('Batalkan Tandai'), findsOneWidget);
      expect(find.text('Urungkan'), findsOneWidget);
      await dismissSnackBarsForTest(tester);

      // Batalkan lalu pulihkan lewat Urungkan.
      await tester.tap(find.byKey(const Key('detail-owned')));
      await tester.pumpAndSettle();
      expect(controller.isOwned('free-07'), isFalse);
      expect(find.text('Tandai Dimiliki'), findsOneWidget);
      await tester.tap(find.text('Urungkan'));
      await tester.pumpAndSettle();
      expect(controller.isOwned('free-07'), isTrue);
      await tester.tap(find.byKey(const Key('sheet-close')));
      await tester.pumpAndSettle();

      // Kartu mode Bookmark juga menyediakan aksi yang sama.
      final item = controller.catalog.firstWhere((e) => e.id == 'free-07');
      controller.toggleBookmark(item);
      await tester.tap(find.byKey(const Key('nav-bookmark')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('card-owned-free-07')), findsOneWidget);
      expect(find.text('Batalkan Tandai'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const Key('card-owned-free-07')));
      expect(
        controller.owned.any((entry) => entry.itemId == 'free-07'),
        isFalse,
      );
    },
  );

  testWidgets('library sync resmi menampilkan Sudah Dimiliki tanpa aksi hapus', (
    tester,
  ) async {
    final steam = AccountSyncRecord(
      provider: 'Steam',
      status: AccountSyncStatus.synced,
      lastAttemptAtUtc: fixedNow,
      lastSuccessAtUtc: fixedNow,
      ownedCount: 1,
      games: const <SyncedGame>[
        SyncedGame(id: 'steam-sf', title: 'Starfall Tactics'),
      ],
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.accountSyncCache: jsonEncode(<String, dynamic>{
        'acc-steam': steam.toJson(),
      }),
    });
    final controller = await _controller();
    final item = controller.catalog.firstWhere((e) => e.id == 'free-07');
    expect(controller.ownershipFor(item)?.isEstimate, isTrue);

    await _pump(tester, controller);
    await tester.tap(find.text('Starfall Tactics'));
    await tester.pumpAndSettle();
    expect(find.text('Sudah Dimiliki'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail-owned')));
    await tester.pumpAndSettle();
    expect(controller.owned, isEmpty);
    expect(find.text('Sudah Dimiliki'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sheet-close')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav-bookmark')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-mode-owned')));
    await tester.pumpAndSettle();
    final syncCard = find.byKey(const Key('owned-card-sync:Steam:starfall tactics'));
    expect(syncCard, findsOneWidget);
    expect(
      find.descendant(
        of: syncCard,
        matching: find.textContaining('Hapus'),
      ),
      findsNothing,
    );
  });

  testWidgets('mode Dimiliki rapi di layar 320 px dengan judul panjang', (
    tester,
  ) async {
    final steam = AccountSyncRecord(
      provider: 'Steam',
      status: AccountSyncStatus.synced,
      lastAttemptAtUtc: fixedNow,
      lastSuccessAtUtc: fixedNow,
      ownedCount: 1,
      games: const <SyncedGame>[
        SyncedGame(
          id: 'long',
          title:
              'The Legend of a Very Long Game Title That Keeps Going On and On',
          playtimeMinutes: 600,
          steamAppId: 999,
        ),
      ],
    );
    final manual = _manualEntry(
      id: 'manual-long',
      title: 'Another Extremely Long Manual Game Title For Narrow Screens',
      store: 'Epic Games Store',
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      StorageKeys.accountSyncCache: jsonEncode(<String, dynamic>{
        'acc-steam': steam.toJson(),
      }),
      StorageKeys.owned: jsonEncode(<Object>[manual.toJson()]),
    });
    final controller = await _controller();
    await _pump(tester, controller, size: const Size(320, 640));
    await tester.tap(find.byKey(const Key('nav-bookmark')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bookmark-mode-owned')));
    await tester.pumpAndSettle();
    expect(find.textContaining('The Legend of a Very Long'), findsOneWidget);
    await _tapVisible(
      tester,
      find.byKey(const Key('owned-remove-manual-long')),
    );
    expect(tester.takeException(), isNull);
  });

}
