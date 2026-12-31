import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/core/formatters.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/main.dart';
import 'package:tagzero/models/bookmark.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_preset.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/backup_codec.dart';
import 'package:tagzero/services/backup_file_picker.dart';
import 'package:tagzero/services/link_launcher.dart';
import 'package:tagzero/state/app_controller.dart';
import 'package:tagzero/ui/widgets/common.dart';

import 'support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 28, 3);

class FakeLinkLauncher extends LinkLauncher {
  final List<String> opened = <String>[];
  bool result = true;

  @override
  Future<bool> openExternal(String url) async {
    opened.add(url);
    return result;
  }
}

class FakeBackupFilePicker extends BackupFilePicker {
  PickedBackupFile? next;

  @override
  Future<PickedBackupFile?> pick() async => next;
}

Future<AppController> newController({
  SharedPreferences? prefs,
  FakeNativeBridge? native,
  FakeLinkLauncher? launcher,
  FakeBackupFilePicker? picker,
  CatalogFailure? failure,
}) async {
  final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
  return AppController(
    prefs: resolvedPrefs,
    catalog: buildSeedCatalog(nowUtc: fixedNow),
    clock: () => fixedNow,
    nativeBridge: native ?? FakeNativeBridge(),
    linkLauncher: launcher ?? FakeLinkLauncher(),
    filePicker: picker ?? FakeBackupFilePicker(),
    credentialStore: FakeCredentialStore(),
    initialFailure: failure,
  );
}

Future<void> pumpApp(WidgetTester tester, AppController controller) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(TagZeroApp(controller: controller));
  await tester.pumpAndSettle();
}

Finder scrollableOf(Key key) => find
    .descendant(of: find.byKey(key), matching: find.byType(Scrollable))
    .first;

Future<void> scrollTo(
  WidgetTester tester,
  Finder target, {
  required Key within,
}) async {
  await tester.scrollUntilVisible(
    target,
    280,
    scrollable: scrollableOf(within),
  );
  await tester.pumpAndSettle();
}

Future<void> dismissSnackBars(WidgetTester tester) async {
  // Selesaikan animasi masuk, lewati durasi 3 detik, lalu selesaikan animasi keluar.
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('Navigasi, chip tipe, preset, dan halaman', () {
    testWidgets(
      'empat tab bawah, chip Semua/Gratis/Diskon, preset bawaan bekerja',
      (tester) async {
        final controller = await newController();
        await pumpApp(tester, controller);

        // Empat tab bawah: Promo | Bookmark | Akun | Pengaturan.
        expect(find.byKey(const Key('nav-promo')), findsOneWidget);
        expect(find.byKey(const Key('nav-bookmark')), findsOneWidget);
        expect(find.byKey(const Key('nav-akun')), findsOneWidget);
        expect(find.byKey(const Key('nav-pengaturan')), findsOneWidget);
        expect(find.byKey(const Key('nav-katalog')), findsNothing);
        expect(find.text('Promo'), findsOneWidget);
        expect(find.text('Bookmark'), findsOneWidget);

        // Katalog default: chip Semua, gratis + diskon = 36 item, 15/halaman.
        expect(find.byKey(const Key('type-chip-all')), findsOneWidget);
        expect(find.byKey(const Key('type-chip-free')), findsOneWidget);
        expect(find.byKey(const Key('type-chip-sale')), findsOneWidget);
        expect(find.byKey(const Key('filter-row-separator')), findsOneWidget);
        expect(find.byKey(const Key('platform-chip-steam')), findsOneWidget);
        expect(
          find.byKey(const Key('platform-chip-googlePlay')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('platform-chip-unknownStore')), findsNothing);
        expect(find.text('36 promo'), findsOneWidget);
        expect(find.byKey(const Key('promo-card-free-07')), findsOneWidget);
        expect(find.text('Tanpa rating'), findsNothing);
        expect(find.textContaining(' · PC'), findsWidgets);
        expect(controller.pagedItems, hasLength(15));
        expect(controller.totalPages, 3);
        expect(controller.currentFilter.selectedTypes, isEmpty);

        // Chip Gratis saja.
        await tester.tap(find.byKey(const Key('type-chip-free')));
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, <PromoCategory>{
          PromoCategory.free,
        });
        expect(find.text('18 promo'), findsOneWidget);
        expect(controller.totalPages, 2);
        expect(find.byKey(const Key('promo-card-free-07')), findsOneWidget);
        expect(find.byKey(const Key('promo-card-sale-01')), findsNothing);

        // Gratis + Diskon bisa dipilih bersamaan.
        await tester.tap(find.byKey(const Key('type-chip-sale')));
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, <PromoCategory>{
          PromoCategory.free,
          PromoCategory.sale,
        });
        expect(find.text('36 promo'), findsOneWidget);

        // Matikan Gratis → hanya Diskon; matikan Diskon → otomatis Semua.
        await tester.tap(find.byKey(const Key('type-chip-free')));
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, <PromoCategory>{
          PromoCategory.sale,
        });
        expect(find.byKey(const Key('promo-card-sale-07')), findsOneWidget);
        await tester.tap(find.byKey(const Key('type-chip-sale')));
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, isEmpty);

        // Preset "PC Gratis Resmi": menyalakan chip Gratis + filter PC + Full Game.
        await tester.ensureVisible(
          find.byKey(const Key('preset-${FilterPreset.builtinPcFreeId}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('preset-${FilterPreset.builtinPcFreeId}')),
        );
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, <PromoCategory>{
          PromoCategory.free,
        });
        expect(controller.currentFilter.platforms, <String>{'PC'});
        expect(controller.currentFilter.promoTypes, <String>{'Full Game'});
        expect(controller.currentSort, SortOption.newest);
        expect(find.text('10 promo'), findsOneWidget);
        expect(find.byKey(const Key('promo-card-free-07')), findsOneWidget);
        expect(find.byKey(const Key('save-filter-button')), findsOneWidget);

        // Preset "Diskon ≥ 75% Rating Bagus": menyalakan chip Diskon + 7 hasil.
        final secondPreset = find.byKey(
          const Key('preset-${FilterPreset.builtinSaleRatingId}'),
        );
        await tester.ensureVisible(secondPreset);
        await tester.pumpAndSettle();
        await tester.tap(secondPreset);
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, <PromoCategory>{
          PromoCategory.sale,
        });
        expect(controller.currentSort, SortOption.discountDesc);
        expect(tester.widget<AppChip>(secondPreset).selected, isTrue);
        expect(find.text('7 promo'), findsOneWidget);
        expect(find.byKey(const Key('promo-card-sale-18')), findsOneWidget);

        // Tab Akun dan Pengaturan.
        await tester.tap(find.byKey(const Key('nav-akun')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('stat-wishlist')), findsOneWidget);
        expect(find.text('Belum ada akun tertaut'), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav-pengaturan')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('export-backup-button')), findsOneWidget);
        expect(find.byKey(const Key('import-backup-button')), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav-promo')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('catalog-scroll')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('pagination 15 per halaman: next lalu prev', (tester) async {
      final controller = await newController();
      await pumpApp(tester, controller);
      await tester.tap(find.byKey(const Key('type-chip-free')));
      await tester.pumpAndSettle();

      expect(controller.pagedItems, hasLength(15));
      expect(controller.totalPages, 2);

      await scrollTo(
        tester,
        find.byKey(const Key('page-prev')),
        within: const Key('catalog-scroll'),
      );
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('15 promo per halaman'), findsOneWidget);
      // Tombol prev nonaktif di halaman pertama; next mengarah ke halaman 2.
      final prevBefore = tester.widget<InkWell>(
        find.descendant(
          of: find.byKey(const Key('page-prev')),
          matching: find.byType(InkWell),
        ),
      );
      expect(prevBefore.onTap, isNull);

      await tester.tap(find.byKey(const Key('page-next')));
      await tester.pumpAndSettle();

      expect(controller.currentPage, 1);
      // Halaman 2 berisi 3 item; item pertama di urutan adalah free-16.
      expect(controller.pagedItems, hasLength(3));
      expect(find.byKey(const Key('promo-card-free-16')), findsOneWidget);

      await scrollTo(
        tester,
        find.byKey(const Key('page-prev')),
        within: const Key('catalog-scroll'),
      );
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('page-prev')));
      await tester.pumpAndSettle();
      expect(controller.currentPage, 0);
      expect(find.byKey(const Key('promo-card-free-07')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Filter, preset, dan empty state', () {
    testWidgets(
      'Simpan Filter muncul saat filter aktif, reset semua, hapus preset bertahan',
      (tester) async {
        final prefs = await SharedPreferences.getInstance();
        final controller = await newController(prefs: prefs);
        await pumpApp(tester, controller);

        expect(find.byKey(const Key('save-filter-button')), findsNothing);

        await tester.tap(find.byKey(const Key('type-chip-sale')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('platform-chip-steam')));
        await tester.pumpAndSettle();
        expect(controller.currentFilter.selectedTypes, <PromoCategory>{
          PromoCategory.sale,
        });
        expect(
          controller.currentFilter.storePlatform,
          BookmarkPlatform.steam,
        );
        expect(find.byKey(const Key('save-filter-button')), findsOneWidget);

        // Simpan Filter sebagai preset pengguna.
        await tester.ensureVisible(find.byKey(const Key('save-filter-button')));
        await tester.tap(find.byKey(const Key('save-filter-button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('preset-name-field')), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('preset-name-field')),
          'Steam Diskon',
        );
        await tester.tap(find.byKey(const Key('preset-save-confirm')));
        await tester.pumpAndSettle();
        expect(
          controller.presets.any((preset) => preset.name == 'Steam Diskon'),
          isTrue,
        );
        await dismissSnackBars(tester);

        // Reset Semua mengosongkan filter, pencarian, platform, dan urutan.
        expect(find.byKey(const Key('reset-all-chip')), findsOneWidget);
        await tester.tap(find.byKey(const Key('reset-all-chip')));
        await tester.pumpAndSettle();
        expect(controller.hasActiveFilter, isFalse);
        expect(controller.currentPage, 0);
        expect(find.byKey(const Key('save-filter-button')), findsNothing);
        expect(find.text('36 promo'), findsOneWidget);
        expect(find.byKey(const Key('reset-all-chip')), findsNothing);

        // Tidak ada ikon hapus inline pada chip preset.
        expect(
          find.byKey(
            const Key('preset-delete-${FilterPreset.builtinPcFreeId}'),
          ),
          findsNothing,
        );

        // Hapus preset bawaan via tekan lama + konfirmasi.
        final presetChip = find.byKey(
          const Key('preset-${FilterPreset.builtinPcFreeId}'),
        );
        await tester.ensureVisible(presetChip);
        await tester.pumpAndSettle();
        await tester.longPress(presetChip);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('confirm-delete-preset')), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm-delete-preset')));
        await tester.pumpAndSettle();
        expect(controller.presetById(FilterPreset.builtinPcFreeId), isNull);
        await dismissSnackBars(tester);

        // Muat ulang controller dengan prefs yang sama: preset terhapus tidak
        // muncul kembali (flag seeded tetap true) dan preset pengguna tetap ada.
        final reloaded = await newController(prefs: prefs);
        expect(reloaded.presetById(FilterPreset.builtinPcFreeId), isNull);
        expect(
          reloaded.presets.any((preset) => preset.name == 'Steam Diskon'),
          isTrue,
        );
        expect(
          reloaded.presetById(FilterPreset.builtinSaleRatingId),
          isNotNull,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('bottom sheet filter, badge, empty state, dan Reset Filter', (
      tester,
    ) async {
      final controller = await newController();
      await pumpApp(tester, controller);

      await tester.tap(find.byKey(const Key('type-chip-sale')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filter-button')));
      await tester.pumpAndSettle();
      expect(find.text('Filter Promo'), findsOneWidget);
      expect(find.text('Terapkan (0)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('sheet-discount-75')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('sheet-rating-80')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('sheet-reviews-50')));
      await tester.pump();
      expect(find.text('Terapkan (3)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('filter-apply')));
      await tester.pumpAndSettle();
      expect(controller.currentFilter.minDiscountPercent, 75);
      expect(controller.currentFilter.minRatingPercent, 80);
      expect(controller.currentFilter.minReviews, 50);
      expect(find.text('7 promo'), findsOneWidget);
      expect(find.text('Filter 3'), findsOneWidget);
      expect(find.byKey(const Key('active-discount')), findsOneWidget);
      expect(find.byKey(const Key('active-rating')), findsOneWidget);
      expect(find.byKey(const Key('active-reviews')), findsOneWidget);

      // Sheet Reset hanya menghapus field sheet (bukan pencarian/platform).
      await tester.tap(find.byKey(const Key('filter-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filter-reset')));
      await tester.pump();
      expect(find.text('Terapkan (0)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('filter-apply')));
      await tester.pumpAndSettle();
      expect(controller.currentFilter.minDiscountPercent, 0);
      expect(controller.currentFilter.selectedTypes, <PromoCategory>{
        PromoCategory.sale,
      });
      expect(find.text('18 promo'), findsOneWidget);

      // Pencarian tanpa hasil → empty state → Reset Filter.
      await tester.enterText(find.byKey(const Key('search-field')), 'zzzz');
      await tester.pumpAndSettle();
      expect(controller.totalFiltered, 0);
      expect(find.byKey(const Key('empty-filter')), findsOneWidget);
      expect(find.byKey(const Key('save-filter-button')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('empty-reset-button')));
      await tester.tap(find.byKey(const Key('empty-reset-button')));
      await tester.pumpAndSettle();
      expect(controller.currentFilter.query, '');
      expect(controller.hasActiveFilter, isFalse);
      expect(find.text('36 promo'), findsOneWidget);
      expect(find.byKey(const Key('empty-filter')), findsNothing);
      final searchField = tester.widget<TextField>(
        find.byKey(const Key('search-field')),
      );
      expect(searchField.controller!.text, '');
      expect(tester.takeException(), isNull);
    });

    testWidgets('pencarian + Persis + aktif chip pencarian', (tester) async {
      final controller = await newController();
      await pumpApp(tester, controller);
      await tester.tap(find.byKey(const Key('type-chip-sale')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('search-field')), 'iron');
      await tester.pumpAndSettle();
      expect(find.text('1 promo'), findsOneWidget);
      expect(find.byKey(const Key('promo-card-sale-01')), findsOneWidget);
      expect(find.byKey(const Key('active-query')), findsOneWidget);

      await tester.tap(find.byKey(const Key('exact-toggle')));
      await tester.pumpAndSettle();
      expect(controller.currentFilter.exact, isTrue);
      expect(find.byKey(const Key('active-exact')), findsOneWidget);
      expect(find.text('1 promo'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('search-field')), 'iro');
      await tester.pumpAndSettle();
      expect(controller.currentFilter.exact, isTrue);
      expect(find.text('0 promo'), findsOneWidget);
      expect(find.byKey(const Key('empty-filter')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Empty state kegagalan katalog', () {
    testWidgets('offline dengan info cache lalu Coba Lagi memulihkan katalog', (
      tester,
    ) async {
      final controller = await newController(
        failure: CatalogFailure.offline(
          staleCacheAtUtc: fixedNow.subtract(const Duration(hours: 2)),
        ),
      );
      await pumpApp(tester, controller);

      expect(find.byKey(const Key('failure-offline')), findsOneWidget);
      expect(find.text('Kamu sedang offline'), findsOneWidget);
      expect(
        find.textContaining('Cache terakhir: 28 Des 2026 08.00 WIB'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('promo-card-free-07')), findsNothing);

      await tester.tap(find.byKey(const Key('retry-button')));
      await tester.pumpAndSettle();
      expect(controller.failure, isNull);
      expect(find.byKey(const Key('failure-offline')), findsNothing);
      expect(find.byKey(const Key('promo-card-free-07')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('timeout dan HTTP 429 menampilkan estimasi Retry-After', (
      tester,
    ) async {
      final timedOut = await newController(failure: CatalogFailure.timeout());
      await pumpApp(tester, timedOut);
      expect(find.byKey(const Key('failure-timeout')), findsOneWidget);
      expect(find.text('Koneksi waktu habis'), findsOneWidget);

      final limited = await newController(
        failure: CatalogFailure.rateLimited(
          retryAfterHeader: '120',
          nowUtc: fixedNow,
          staleCacheAtUtc: fixedNow.subtract(const Duration(minutes: 30)),
        ),
      );
      await tester.pumpWidget(TagZeroApp(controller: limited));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('failure-rate-limit')), findsOneWidget);
      expect(find.text('Terlalu banyak permintaan (429)'), findsOneWidget);
      expect(find.textContaining('Retry-After: 120 dtk'), findsOneWidget);
      expect(find.textContaining('10.02 WIB'), findsOneWidget);
      expect(find.textContaining('±2 mnt'), findsOneWidget);
      expect(
        find.textContaining('Cache terakhir: 28 Des 2026 09.30 WIB'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('retry-button')));
      await tester.pumpAndSettle();
      expect(limited.failure, isNull);
      expect(find.byKey(const Key('promo-card-free-07')), findsOneWidget);

      // Tanpa header Retry-After tetap menampilkan pesan yang jelas.
      final limitedNoHeader = await newController(
        failure: CatalogFailure.rateLimited(nowUtc: fixedNow),
      );
      await tester.pumpWidget(TagZeroApp(controller: limitedNoHeader));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('failure-rate-limit')), findsOneWidget);
      expect(find.textContaining('Retry-After tidak tersedia'), findsOneWidget);
      await tester.tap(find.byKey(const Key('retry-button')));
      await tester.pumpAndSettle();
      expect(limitedNoHeader.failure, isNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('Aksi promo, keranjang, dan detail', () {
    testWidgets(
      'salin, bagikan, klaim, wishlist, keranjang, dan detail sheet',
      (tester) async {
        final native = FakeNativeBridge();
        final launcher = FakeLinkLauncher();
        final controller = await newController(
          native: native,
          launcher: launcher,
        );
        final clipboardCalls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                clipboardCalls.add(call);
                return null;
              }
              if (call.method == 'Clipboard.getData') {
                return <String, dynamic>{'text': ''};
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await pumpApp(tester, controller);
        final item = controller.catalog.firstWhere((e) => e.id == 'free-07');
        final expectedText = PromoText.build(item);

        // Salin.
        await tester.ensureVisible(find.byKey(const Key('card-copy-free-07')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('card-copy-free-07')));
        await tester.pumpAndSettle();
        expect(clipboardCalls, hasLength(1));
        final clipboardData =
            clipboardCalls.single.arguments as Map<Object?, Object?>;
        expect(clipboardData['text'], expectedText);
        expect(find.text('Teks promo disalin ke papan klip.'), findsOneWidget);
        await dismissSnackBars(tester);

        // Bagikan.
        await tester.tap(find.byKey(const Key('card-share-free-07')));
        await tester.pump();
        expect(native.sharedTexts, hasLength(1));
        expect(native.sharedTexts.single.text, expectedText);
        expect(native.sharedTexts.single.subject, 'Starfall Tactics');
        expect(
          expectedText,
          startsWith(
            'Starfall Tactics — Steam/PC\n'
            'Gratis Rp0 (normal Rp219.000)\n'
            'Batas: s.d. 29 Des 2026 04.00 WIB\n'
            'Link: https://store.steampowered.com/',
          ),
        );
        expect(expectedText.split('\n'), hasLength(4));

        // Klaim → buka URL di browser eksternal (fake).
        await tester.tap(find.byKey(const Key('card-claim-free-07')));
        await tester.pump();
        expect(launcher.opened, <String>[item.targetUrl]);

        // Wishlist + keranjang.
        await tester.tap(find.byKey(const Key('card-wishlist-free-07')));
        await tester.pumpAndSettle();
        expect(controller.isInWishlist('free-07'), isTrue);
        expect(find.text('Ditambahkan ke wishlist.'), findsOneWidget);
        await dismissSnackBars(tester);

        await tester.tap(find.byKey(const Key('card-cart-free-07')));
        await tester.pumpAndSettle();
        expect(controller.isInCart('free-07'), isTrue);
        expect(find.text('Ditambahkan ke keranjang.'), findsOneWidget);
        await dismissSnackBars(tester);

        // Kembali ke atas agar tombol keranjang di header terbangun.
        await tester.drag(
          find.byKey(const Key('catalog-scroll')),
          const Offset(0, 1200),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('cart-button')), findsOneWidget);

        // Sheet keranjang: hapus item.
        await tester.tap(find.byKey(const Key('cart-button')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'cart sheet open');
        expect(find.text('Keranjang (1)'), findsOneWidget);
        expect(find.byKey(const Key('cart-remove-free-07')), findsOneWidget);
        await tester.tap(find.byKey(const Key('cart-remove-free-07')));
        await tester.pumpAndSettle();
        expect(controller.cart, isEmpty);
        expect(find.text('Keranjang kosong'), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: 'cart sheet after remove',
        );
        await tester.tap(find.byKey(const Key('sheet-close')));
        await tester.pumpAndSettle();

        // Detail sheet.
        await tester.ensureVisible(find.text('Starfall Tactics'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Starfall Tactics'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'detail sheet open');
        expect(find.text('Detail promo'), findsOneWidget);
        expect(find.byKey(const Key('detail-claim')), findsOneWidget);
        expect(find.byKey(const Key('detail-copy')), findsOneWidget);
        expect(find.byKey(const Key('detail-share')), findsOneWidget);
        expect(find.byKey(const Key('detail-wishlist')), findsOneWidget);
        expect(find.byKey(const Key('detail-cart')), findsOneWidget);
        expect(find.text('Di Wishlist'), findsOneWidget);

        await tester.tap(find.byKey(const Key('detail-copy')));
        await tester.pumpAndSettle();
        expect(clipboardCalls, hasLength(2));
        expect(find.text('Teks promo disalin ke papan klip.'), findsOneWidget);
        await dismissSnackBars(tester);

        await tester.tap(find.byKey(const Key('detail-share')));
        await tester.pumpAndSettle();
        expect(native.sharedTexts, hasLength(2));
        expect(native.sharedTexts.last.text, expectedText);

        await tester.tap(find.byKey(const Key('detail-cart')));
        await tester.pumpAndSettle();
        expect(controller.isInCart('free-07'), isTrue);
        await dismissSnackBars(tester);

        await tester.tap(find.byKey(const Key('detail-wishlist')));
        await tester.pumpAndSettle();
        expect(controller.isInWishlist('free-07'), isFalse);
        expect(find.text('Wishlist'), findsOneWidget);
        await dismissSnackBars(tester);
        await tester.tap(find.byKey(const Key('sheet-close')));
        await tester.pumpAndSettle();
        expect(find.text('Detail promo'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Backup JSON', () {
    testWidgets('ekspor memanggil native shareBackup dengan JSON schema v1', (
      tester,
    ) async {
      final native = FakeNativeBridge();
      final controller = await newController(native: native);
      final saleItem = controller.catalog.firstWhere((e) => e.id == 'sale-01');
      controller.toggleWishlist(saleItem);
      controller.toggleBookmark(saleItem);

      await pumpApp(tester, controller);
      await tester.tap(find.byKey(const Key('nav-pengaturan')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export-backup-button')));
      await tester.pumpAndSettle();
      expect(native.sharedBackups, hasLength(1));
      final backup = native.sharedBackups.single;
      expect(
        RegExp(r'^tagzero-backup-\d{8}-\d{6}\.json$').hasMatch(backup.fileName),
        isTrue,
        reason: backup.fileName,
      );
      final data = jsonDecode(backup.json) as Map<String, dynamic>;
      expect(data['schemaVersion'], 1);
      expect(data['appVersion'], AppInfo.version);
      expect(
        (data['wishlist'] as List<dynamic>).map(
          (entry) => (entry as Map<String, dynamic>)['itemId'],
        ),
        <String>['sale-01'],
      );
      expect(
        (data['bookmarks'] as List<dynamic>).map(
          (entry) => (entry as Map<String, dynamic>)['itemId'],
        ),
        <String>['sale-01'],
      );
      expect(find.text('Backup JSON siap dibagikan.'), findsOneWidget);
      await dismissSnackBars(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('impor: preview, Merge, Replace, dan berkas tidak valid', (
      tester,
    ) async {
      final picker = FakeBackupFilePicker();
      final controller = await newController(picker: picker);
      final catalog = controller.catalog;
      final sale01 = catalog.firstWhere((e) => e.id == 'sale-01');
      final sale02 = catalog.firstWhere((e) => e.id == 'sale-02');
      final sale03 = catalog.firstWhere((e) => e.id == 'sale-03');
      controller.toggleWishlist(sale01);

      BackupData makeBackup({
        required List<UserGameEntry> wishlist,
        List<UserGameEntry> cart = const <UserGameEntry>[],
        List<UserGameEntry> owned = const <UserGameEntry>[],
        List<LinkedAccount> accounts = const <LinkedAccount>[],
        List<FilterPreset> presets = const <FilterPreset>[],
        FilterState? freeFilter,
        SortOption? freeSort,
      }) {
        return BackupData(
          exportedAtUtc: fixedNow,
          appVersion: AppInfo.version,
          wishlist: wishlist,
          cart: cart,
          owned: owned,
          linkedAccounts: accounts,
          filters: <PromoCategory, FilterState>{
            PromoCategory.free: freeFilter ?? FilterState.empty(),
            PromoCategory.sale: FilterState.empty(),
          },
          sorts: <PromoCategory, SortOption>{
            PromoCategory.free: freeSort ?? SortOption.newest,
            PromoCategory.sale: SortOption.discountDesc,
          },
          presets: presets,
        );
      }

      void queue(BackupData data, {String name = 'backup.json'}) {
        final bytes = utf8.encode(BackupCodec.encode(data));
        picker.next = PickedBackupFile(
          name: name,
          bytes: bytes,
          size: bytes.length,
        );
      }

      await pumpApp(tester, controller);
      await tester.tap(find.byKey(const Key('nav-pengaturan')));
      await tester.pumpAndSettle();

      // 1) Merge.
      final incomingEntry = UserGameEntry.fromCatalogItem(
        sale02,
        nowUtc: fixedNow,
      );
      final incomingAccount = LinkedAccount(
        id: 'acc-impor',
        provider: 'Steam',
        label: 'Akun impor',
        linkedAtUtc: fixedNow,
        updatedAtUtc: fixedNow,
      );
      queue(
        makeBackup(
          wishlist: <UserGameEntry>[incomingEntry],
          accounts: <LinkedAccount>[incomingAccount],
        ),
      );

      await tester.tap(find.byKey(const Key('import-backup-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-merge')), findsOneWidget);
      expect(find.byKey(const Key('import-replace')), findsOneWidget);
      expect(find.byKey(const Key('import-cancel')), findsOneWidget);
      // Belum ada mutasi sebelum pengguna memilih mode.
      expect(controller.wishlist, hasLength(1));
      expect(controller.linkedAccounts, isEmpty);

      await tester.tap(find.byKey(const Key('import-merge')));
      await tester.pumpAndSettle();
      expect(controller.wishlist, hasLength(2));
      expect(controller.wishlist.map((e) => e.itemId).toSet(), <String>{
        'sale-01',
        'sale-02',
      });
      expect(controller.linkedAccounts.single.label, 'Akun impor');
      expect(
        find.textContaining(
          'Backup digabungkan: 2 wishlist, 0 keranjang, 0 koleksi, 0 bookmark, 1 akun, 2 preset',
        ),
        findsOneWidget,
      );
      await dismissSnackBars(tester);

      // 2) Replace.
      final ownedEntry = UserGameEntry.fromCatalogItem(
        sale03,
        nowUtc: fixedNow,
      );
      queue(
        makeBackup(
          wishlist: const <UserGameEntry>[],
          owned: <UserGameEntry>[ownedEntry],
          freeFilter: FilterState(query: 'impor'),
          freeSort: SortOption.titleAsc,
        ),
      );
      await tester.tap(find.byKey(const Key('import-backup-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import-replace')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import-replace')));
      await tester.pumpAndSettle();
      expect(controller.wishlist, isEmpty);
      expect(controller.cart, isEmpty);
      expect(controller.owned.single.itemId, 'sale-03');
      expect(controller.linkedAccounts, isEmpty);
      expect(controller.presets, isEmpty);
      expect(controller.currentFilter.query, 'impor');
      expect(controller.currentFilter.selectedTypes, <PromoCategory>{
        PromoCategory.free,
      });
      expect(controller.currentSort, SortOption.titleAsc);
      expect(
        find.textContaining(
          'Backup ditimpa: 0 wishlist, 0 keranjang, 1 koleksi, 0 bookmark, 0 akun, 0 preset',
        ),
        findsOneWidget,
      );
      await dismissSnackBars(tester);

      // 3) Berkas non-.json ditolak tanpa mengubah data lokal.
      queue(
        makeBackup(wishlist: <UserGameEntry>[incomingEntry]),
        name: 'backup.txt',
      );
      await tester.tap(find.byKey(const Key('import-backup-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-merge')), findsNothing);
      expect(find.textContaining('harus berekstensi .json'), findsOneWidget);
      expect(controller.owned.single.itemId, 'sale-03');
      expect(controller.wishlist, isEmpty);
      await dismissSnackBars(tester);

      // 4) JSON rusak ditolak dengan pesan validasi.
      final badBytes = utf8.encode('{"schemaVersion": 99}');
      picker.next = PickedBackupFile(
        name: 'rusak.json',
        bytes: badBytes,
        size: badBytes.length,
      );
      await tester.tap(find.byKey(const Key('import-backup-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-merge')), findsNothing);
      expect(find.textContaining('field wajib'), findsOneWidget);
      expect(controller.owned.single.itemId, 'sale-03');
      await dismissSnackBars(tester);

      // 5) Membatalkan dialog preview tidak mengubah data.
      queue(makeBackup(wishlist: <UserGameEntry>[incomingEntry]));
      await tester.tap(find.byKey(const Key('import-backup-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('import-cancel')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('import-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-merge')), findsNothing);
      expect(controller.wishlist, isEmpty);
      expect(controller.owned.single.itemId, 'sale-03');
      expect(tester.takeException(), isNull);
    });
  });

  group('Akun, tema, dan atribusi', () {
    testWidgets('tambah/hapus akun metadata, ganti tema, buka atribusi', (
      tester,
    ) async {
      final launcher = FakeLinkLauncher();
      final controller = await newController(launcher: launcher);
      await pumpApp(tester, controller);

      await tester.tap(find.byKey(const Key('nav-akun')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('empty-accounts')), findsOneWidget);
      expect(
        find.text('Hanya metadata akun yang tersimpan lokal.'),
        findsOneWidget,
      );

      // Kartu ringkasan membuka daftar/sheet terkait.
      await tester.tap(find.byKey(const Key('stat-wishlist')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('collection-empty-wishlist')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('collection-tab-owned')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('collection-empty-owned')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sheet-close')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('stat-cart')));
      await tester.pumpAndSettle();
      expect(find.text('Keranjang kosong'), findsOneWidget);
      await tester.tap(find.byKey(const Key('sheet-close')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('stat-owned')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('collection-empty-owned')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sheet-close')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add-account-button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('account-provider-Epic Games')),
        findsNothing,
      );
      expect(find.byKey(const Key('account-provider-GOG')), findsNothing);
      expect(
        find.byKey(const Key('account-provider-Google Play')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('account-provider-Unknown Provider')),
        findsNothing,
      );
      expect(find.byKey(const Key('account-provider-Manual')), findsNothing);
      await tester.tap(find.byKey(const Key('account-provider-Steam')));
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('account-label-field')),
        'Akun Steam utama',
      );
      await tester.tap(find.byKey(const Key('account-save-confirm')));
      await tester.pumpAndSettle();
      expect(controller.linkedAccounts, hasLength(1));
      final account = controller.linkedAccounts.single;
      expect(account.provider, 'Steam');
      expect(account.label, 'Akun Steam utama');
      expect(find.byKey(Key('account-card-${account.id}')), findsOneWidget);
      expect(find.text('Akun Steam ditambahkan.'), findsOneWidget);
      await dismissSnackBars(tester);

      await tester.tap(find.byKey(Key('account-card-${account.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account-delete-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirm-remove-account')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-remove-account')));
      await tester.pumpAndSettle();
      expect(controller.linkedAccounts, isEmpty);
      expect(find.byKey(const Key('empty-accounts')), findsOneWidget);
      await dismissSnackBars(tester);

      await tester.tap(find.byKey(const Key('nav-pengaturan')));
      await tester.pumpAndSettle();
      expect(
        find.text('Tampilan gelap untuk kenyamanan membaca.'),
        findsOneWidget,
      );
      expect(find.textContaining('#0F1115'), findsNothing);
      await scrollTo(
        tester,
        find.byKey(const Key('theme-switch')),
        within: const Key('settings-scroll'),
      );
      expect(controller.isDarkMode, isTrue);
      await tester.tap(find.byKey(const Key('theme-switch')));
      await tester.pumpAndSettle();
      expect(controller.isDarkMode, isFalse);
      expect(controller.themeMode, ThemeMode.light);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      // Atribusi membuka URL resmi di launcher eksternal.
      await scrollTo(
        tester,
        find.byKey(const Key('link-gamerpower')),
        within: const Key('settings-scroll'),
      );
      expect(find.text('Sumber promo game & loot gratis.'), findsOneWidget);
      expect(
        find.text('Sumber harga diskon & perbandingan toko PC.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('link-gamerpower')));
      await tester.pump();
      expect(launcher.opened.last, 'https://www.gamerpower.com');

      await scrollTo(
        tester,
        find.byKey(const Key('link-cheapshark')),
        within: const Key('settings-scroll'),
      );
      await tester.tap(find.byKey(const Key('link-cheapshark')));
      await tester.pump();
      expect(launcher.opened.last, 'https://www.cheapshark.com');

      await scrollTo(
        tester,
        find.byKey(const Key('link-frankfurter')),
        within: const Key('settings-scroll'),
      );
      await tester.tap(find.byKey(const Key('link-frankfurter')));
      await tester.pump();
      expect(launcher.opened.last, 'https://frankfurter.dev');

      await scrollTo(
        tester,
        find.text(AppInfo.version),
        within: const Key('settings-scroll'),
      );
      expect(find.text(AppInfo.version), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
