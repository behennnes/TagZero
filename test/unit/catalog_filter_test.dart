import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/data/seed_catalog.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_preset.dart';
import 'package:tagzero/models/filter_state.dart';

void main() {
  final now = DateTime.utc(2026, 12, 28, 3);
  final catalog = buildSeedCatalog(nowUtc: now);
  final freeItems = catalog
      .where((item) => item.category == PromoCategory.free)
      .toList();
  final saleItems = catalog
      .where((item) => item.category == PromoCategory.sale)
      .toList();

  List<String> ids(List<CatalogItem> items) =>
      items.map((item) => item.id).toList();

  group('Seed katalog lokal', () {
    test('18 gratis + 18 diskon, id unik, URL resmi valid', () {
      expect(freeItems, hasLength(18));
      expect(saleItems, hasLength(18));
      expect(catalog.map((item) => item.id).toSet(), hasLength(36));
      for (final item in catalog) {
        expect(item.title.trim(), isNotEmpty);
        expect(item.targetUrl.startsWith('https://'), isTrue, reason: item.id);
        final uri = Uri.parse(item.targetUrl);
        expect(uri.host, isNotEmpty);
        expect(item.targetUrl.contains('dealID='), isFalse, reason: item.id);
        expect(item.targetUrl.toLowerCase(), isNot(contains('gamerpower.net')));
        expect(item.startsAtUtc.isAfter(now), isFalse, reason: item.id);
        if (item.endsAtUtc != null) {
          expect(item.endsAtUtc!.isAfter(now), isTrue, reason: item.id);
        }
        if (item.category == PromoCategory.free) {
          expect(item.effectivePriceIdr, 0);
          expect(item.discountPercent, 100);
        } else {
          expect(item.effectivePriceIdr, greaterThan(0));
          expect(item.effectivePriceIdr, lessThan(item.normalPriceIdr));
          expect(item.ratingPercent, isNotNull);
          expect(item.reviewCount, isNotNull);
        }
      }
    });

    test('ada item gratis yang berakhir < 24 jam untuk aksen urgent', () {
      final urgent = freeItems.where(
        (item) => item.endsAtUtc != null &&
            item.endsAtUtc!.difference(now) < const Duration(hours: 24),
      );
      expect(urgent, isNotEmpty);
    });
  });

  group('Preset bawaan', () {
    test('dua preset bawaan tersedia dengan id dan nama yang benar', () {
      final builtins = FilterPreset.builtins();
      expect(builtins, hasLength(2));
      expect(builtins[0].name, 'PC Gratis Resmi');
      expect(builtins[0].category, PromoCategory.free);
      expect(builtins[0].sortOption, SortOption.newest);
      expect(builtins[1].name, 'Diskon ≥ 75% Rating Bagus');
      expect(builtins[1].category, PromoCategory.sale);
      expect(builtins[1].sortOption, SortOption.discountDesc);
    });

    test('"PC Gratis Resmi" menghasilkan promo PC Full Game', () {
      final preset = FilterPreset.builtins()[0];
      final results = preset.filterState.apply(
        catalog,
        preset.category,
        preset.sortOption,
      );
      expect(results, isNotEmpty);
      expect(results, hasLength(10));
      for (final item in results) {
        expect(item.category, PromoCategory.free);
        expect(item.platforms, contains('PC'));
        expect(item.promoType, 'Full Game');
      }
      // Urut terbaru: free-07 ditambahkan 14 jam lalu.
      expect(results.first.id, 'free-07');
    });

    test('"Diskon ≥ 75% Rating Bagus" menghasilkan 7 item sesuai kriteria', () {
      final preset = FilterPreset.builtins()[1];
      final results = preset.filterState.apply(
        catalog,
        preset.category,
        preset.sortOption,
      );
      expect(ids(results), <String>[
        'sale-18',
        'sale-04',
        'sale-01',
        'sale-02',
        'sale-03',
        'sale-05',
        'sale-06',
      ]);
      for (final item in results) {
        expect(item.category, PromoCategory.sale);
        expect(item.platforms, contains('PC'));
        expect(item.discountPercent, greaterThanOrEqualTo(75));
        expect(item.ratingPercent, greaterThanOrEqualTo(80));
        expect(item.reviewCount, greaterThanOrEqualTo(50));
      }
    });
  });

  group('FilterState', () {
    test('pencarian substring vs Persis (kata utuh)', () {
      final substring = FilterState(query: 'iron');
      final exact = FilterState(query: 'iron', exact: true);
      final partialExact = FilterState(query: 'iro', exact: true);
      final multiExact = FilterState(query: 'steam iron', exact: true);

      List<String> match(FilterState filter, PromoCategory category) =>
          ids(filter.apply(catalog, category, SortOption.newest));

      expect(match(substring, PromoCategory.sale), <String>['sale-01']);
      expect(match(exact, PromoCategory.sale), <String>['sale-01']);
      expect(match(partialExact, PromoCategory.sale), isEmpty);
      expect(match(multiExact, PromoCategory.sale), <String>['sale-01']);
      // "pc" sebagai kata utuh cocok lewat platform.
      expect(
        FilterState(query: 'PC', exact: true).apply(
          catalog,
          PromoCategory.sale,
          SortOption.newest,
        ).length,
        greaterThan(10),
      );
    });

    test('filter sekunder, platform, toko, dan jenis promo', () {
      FilterState filter({
        Set<String> platforms = const <String>{},
        Set<String> stores = const <String>{},
        Set<String> promoTypes = const <String>{},
        int minDiscount = 0,
        int minRating = 0,
        int minReviews = 0,
        int? maxPrice,
      }) => FilterState(
        platforms: platforms,
        stores: stores,
        promoTypes: promoTypes,
        minDiscountPercent: minDiscount,
        minRatingPercent: minRating,
        minReviews: minReviews,
        maxPriceIdr: maxPrice,
      );

      expect(
        ids(
          filter(platforms: {'Console'}).apply(
            catalog,
            PromoCategory.sale,
            SortOption.newest,
          ),
        ),
        <String>['sale-16'],
      );
      expect(
        ids(
          filter(promoTypes: {'DLC'}).apply(
            catalog,
            PromoCategory.sale,
            SortOption.newest,
          ),
        ),
        <String>['sale-13'],
      );
      expect(
        ids(
          filter(stores: {'itch.io'}).apply(
            catalog,
            PromoCategory.sale,
            SortOption.newest,
          ),
        ),
        <String>['sale-10', 'sale-15'],
      );
      expect(
        ids(
          filter(minDiscount: 90).apply(
            catalog,
            PromoCategory.sale,
            SortOption.newest,
          ),
        ),
        <String>['sale-07', 'sale-17', 'sale-18'],
      );
      expect(
        ids(
          filter(minRating: 90, minReviews: 100).apply(
            catalog,
            PromoCategory.sale,
            SortOption.newest,
          ),
        ),
        <String>['sale-01', 'sale-03', 'sale-05', 'sale-10', 'sale-18'],
      );
      expect(
        ids(
          filter(maxPrice: 25000).apply(
            catalog,
            PromoCategory.sale,
            SortOption.newest,
          ),
        ),
        <String>['sale-07', 'sale-15', 'sale-17', 'sale-18'],
      );
      // minDiscount hanya berlaku di tab Diskon.
      final freeIgnored = filter(minDiscount: 90).apply(
        catalog,
        PromoCategory.free,
        SortOption.newest,
      );
      expect(freeIgnored, hasLength(18));
      // Filter tanpa rating (null) tersingkir saat minRating aktif.
      expect(
        filter(minRating: 1).apply(
          catalog,
          PromoCategory.free,
          SortOption.newest,
        ),
        isEmpty,
      );
    });

    test('sheetActiveCount mengikuti field yang berlaku per tab', () {
      final filter = FilterState(
        query: 'abc',
        exact: true,
        platforms: const <String>{'PC'},
        minDiscountPercent: 50,
        maxPriceIdr: 100000,
        minRatingPercent: 80,
        minReviews: 50,
        promoTypes: const <String>{'Full Game'},
      );
      expect(filter.sheetActiveCount(PromoCategory.sale), 5);
      expect(filter.sheetActiveCount(PromoCategory.free), 3);
      expect(filter.isActive, isTrue);
      expect(FilterState.empty().isActive, isFalse);
    });

    test('resetSheetFields mempertahankan pencarian, Persis, platform', () {
      final filter = FilterState(
        query: 'steam',
        exact: true,
        platforms: const <String>{'PC'},
        stores: const <String>{'Steam'},
        minDiscountPercent: 75,
        minRatingPercent: 80,
        minReviews: 50,
        maxPriceIdr: 100000,
      );
      final reset = filter.resetSheetFields();
      expect(reset.query, 'steam');
      expect(reset.exact, isTrue);
      expect(reset.platforms, <String>{'PC'});
      expect(reset.stores, isEmpty);
      expect(reset.promoTypes, isEmpty);
      expect(reset.minDiscountPercent, 0);
      expect(reset.minRatingPercent, 0);
      expect(reset.minReviews, 0);
      expect(reset.maxPriceIdr, isNull);
    });

    test('JSON roundtrip dan toleransi tipe', () {
      final filter = FilterState(
        query: 'sega',
        exact: true,
        platforms: const <String>{'PC', 'Android'},
        stores: const <String>{'Steam'},
        promoTypes: const <String>{'Full Game'},
        minDiscountPercent: 75,
        minRatingPercent: 80,
        minReviews: 50,
        maxPriceIdr: 250000,
      );
      expect(FilterState.fromJson(filter.toJson()), filter);
      expect(filter.toJson()['platforms'], <String>['Android', 'PC']);
      final tolerant = FilterState.fromJson(<String, dynamic>{
        'query': 123,
        'platforms': 'PC',
        'minDiscountPercent': '150',
        'maxPriceIdr': '-10',
      });
      expect(tolerant.query, '');
      expect(tolerant.platforms, isEmpty);
      expect(tolerant.minDiscountPercent, 100);
      expect(tolerant.maxPriceIdr, 0);
    });
  });

  group('12 mode pengurutan', () {
    test('semua SortOption punya id unik dan 12 nilai', () {
      expect(SortOption.values, hasLength(12));
      expect(SortOption.values.map((option) => option.id).toSet(), hasLength(12));
      for (final option in SortOption.values) {
        expect(SortOption.tryParse(option.id), option);
      }
      expect(SortOption.tryParse('entah'), isNull);
      expect(SortOption.defaultFor(PromoCategory.free), SortOption.newest);
      expect(SortOption.defaultFor(PromoCategory.sale), SortOption.discountDesc);
    });

    test('hasil pertama tiap mode pada tab Diskon deterministik', () {
      final filter = FilterState.empty();
      String first(SortOption sort) =>
          filter.apply(catalog, PromoCategory.sale, sort).first.id;

      expect(first(SortOption.newest), 'sale-01');
      expect(first(SortOption.discountDesc), 'sale-07');
      expect(first(SortOption.priceAsc), 'sale-17');
      expect(first(SortOption.priceDesc), 'sale-16');
      expect(first(SortOption.endingSoon), 'sale-02');
      expect(first(SortOption.ratingDesc), 'sale-05');
      expect(first(SortOption.reviewsDesc), 'sale-05');
      expect(first(SortOption.savingsDesc), 'sale-01');
      expect(first(SortOption.valueDesc), 'sale-18');
      expect(first(SortOption.titleAsc), 'sale-02');
      expect(first(SortOption.titleDesc), 'sale-06');
      expect(first(SortOption.storeAsc), 'sale-04');
    });

    test('endingSoon menaruh item tanpa batas waktu di belakang', () {
      final filter = FilterState(stores: const <String>{'itch.io'});
      final result = filter.apply(catalog, PromoCategory.sale, SortOption.endingSoon);
      expect(ids(result), <String>['sale-15', 'sale-10']);
      expect(result.last.endsAtUtc, isNull);
    });

    test('mode gratis: termurah & termahal sama-sama Rp0 tetapi tetap stabil', () {
      final filter = FilterState.empty();
      final asc = filter.apply(catalog, PromoCategory.free, SortOption.priceAsc);
      final asc2 = filter.apply(catalog, PromoCategory.free, SortOption.priceAsc);
      expect(ids(asc), ids(asc2));
      expect(asc, hasLength(18));
    });
  });
}
