import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/main.dart';
import 'package:tagzero/models/bookmark.dart';
import 'package:tagzero/services/link_launcher.dart';
import 'package:tagzero/state/app_controller.dart';

import 'support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

class _NoopLinkLauncher extends LinkLauncher {
  @override
  Future<bool> openExternal(String url) async => true;
}

Future<AppController> _controller() async {
  final prefs = await SharedPreferences.getInstance();
  return AppController(
    prefs: prefs,
    catalog: buildSeedCatalog(nowUtc: fixedNow),
    clock: () => fixedNow,
    nativeBridge: FakeScanNativeBridge(),
    linkLauncher: _NoopLinkLauncher(),
    credentialStore: FakeCredentialStore(),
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
      final controller = await _controller();
      final ids = <String>[
        'free-01', // Epic Games Store
        'free-04', // GOG
        'free-05', // itch.io
        'free-07', // Steam
        'free-08', // Google Play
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
}
