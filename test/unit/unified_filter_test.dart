import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/models/store_platform.dart';

CatalogItem _item({
  required String id,
  required String title,
  String store = 'Steam',
  PromoCategory category = PromoCategory.sale,
  int normalPriceIdr = 100000,
  int salePriceIdr = 50000,
}) {
  return CatalogItem(
    id: id,
    title: title,
    store: store,
    platforms: const <String>['PC'],
    promoType: 'Full Game',
    category: category,
    description: 'Deskripsi',
    targetUrl: 'https://store.example/$id',
    normalPriceIdr: normalPriceIdr,
    salePriceIdr: salePriceIdr,
    startsAtUtc: DateTime.utc(2026, 12, 20),
  );
}

void main() {
  final free = _item(
    id: 'free-1',
    title: 'Game Gratis',
    category: PromoCategory.free,
    salePriceIdr: 0,
  );
  final sale = _item(id: 'sale-1', title: 'Game Diskon');
  final regular = _item(
    id: 'regular-1',
    title: 'Game Normal',
    normalPriceIdr: 100000,
    salePriceIdr: 100000,
  );
  final epic = _item(
    id: 'epic-1',
    title: 'Game Epic',
    store: 'Epic Games Store',
    category: PromoCategory.free,
    salePriceIdr: 0,
  );
  final legacy = _item(
    id: 'legacy-unknown',
    title: 'Game Toko Lama',
    store: 'Unknown Store',
    category: PromoCategory.free,
    salePriceIdr: 0,
  );
  final all = <CatalogItem>[free, sale, regular, epic, legacy];

  List<String> ids(FilterState filter) => filter
      .applyUnified(all, SortOption.newest)
      .map((item) => item.id)
      .toList();

  test('query kosong Semua hanya memuat promo gratis dan diskon aktif', () {
    expect(regular.isRegularPrice, isTrue);
    expect(sale.isRegularPrice, isFalse);
    expect(ids(FilterState()), <String>[
      'epic-1',
      'free-1',
      'legacy-unknown',
      'sale-1',
    ]);
  });

  test('chip Gratis, Diskon, dan kombinasi menyaring tipe dengan benar', () {
    expect(
      ids(FilterState(selectedTypes: const <PromoCategory>{PromoCategory.free})),
      <String>['epic-1', 'free-1', 'legacy-unknown'],
    );
    expect(
      ids(FilterState(selectedTypes: const <PromoCategory>{PromoCategory.sale})),
      <String>['sale-1'],
    );
    expect(
      ids(
        FilterState(
          selectedTypes: const <PromoCategory>{
            PromoCategory.free,
            PromoCategory.sale,
          },
        ),
      ),
      <String>['epic-1', 'free-1', 'legacy-unknown', 'sale-1'],
    );
  });

  test('query terisi Semua menyertakan harga normal, tipe lain tidak', () {
    final semua = FilterState(query: 'game');
    expect(ids(semua), contains('regular-1'));
    // Query tetap menyaring katalog lokal.
    expect(ids(FilterState(query: 'normal')), <String>['regular-1']);

    final gratis = FilterState(
      query: 'game',
      selectedTypes: const <PromoCategory>{PromoCategory.free},
    );
    expect(ids(gratis), isNot(contains('regular-1')));

    final diskon = FilterState(
      query: 'game',
      selectedTypes: const <PromoCategory>{PromoCategory.sale},
    );
    expect(ids(diskon), <String>['sale-1']);

    final kombinasi = FilterState(
      query: 'game',
      selectedTypes: const <PromoCategory>{
        PromoCategory.free,
        PromoCategory.sale,
      },
    );
    expect(ids(kombinasi), isNot(contains('regular-1')));
  });

  test('chip platform toko menyaring lima platform dan Semua menjaga toko lama', () {
    expect(
      ids(FilterState(storePlatform: BookmarkPlatform.epicGames)),
      <String>['epic-1'],
    );
    expect(
      ids(FilterState(storePlatform: BookmarkPlatform.gog)),
      isEmpty,
    );
    final play = _item(
      id: 'play-1',
      title: 'Game Play',
      store: 'Google Play',
      category: PromoCategory.free,
      salePriceIdr: 0,
    );
    expect(
      FilterState(
        storePlatform: BookmarkPlatform.googlePlay,
      ).applyUnified(<CatalogItem>[...all, play], SortOption.newest).map(
        (item) => item.id,
      ),
      <String>['play-1'],
    );
    expect(BookmarkPlatform.fromStore('Google Play'), BookmarkPlatform.googlePlay);
    expect(ids(FilterState()), contains('legacy-unknown'));
    final tanpaQuery = FilterState(storePlatform: BookmarkPlatform.gog);
    expect(tanpaQuery.applyUnified(all, SortOption.newest), isEmpty);

    // Store tak dikenal tidak menjadi chip platform dan dibuang saat decode.
    expect(BookmarkPlatform.fromStore('Unknown Store'), isNull);
    final decoded = FilterState.fromJson(<String, dynamic>{
      'stores': <String>['Unknown Store', 'Steam', 'Google Play'],
    });
    expect(decoded.stores, <String>{'Steam', 'Google Play'});
    expect(FilterState.fromJson(<String, dynamic>{
      'stores': <String>['Unknown Store'],
    }).stores, isEmpty);
  });
}
