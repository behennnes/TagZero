import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/services/api/api_support.dart';
import 'package:tagzero/services/catalog_repository.dart';
import 'package:tagzero/state/app_controller.dart';

import '../support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 6);

http.Response _json(Object? body, {int status = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: const <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
  );
}

CatalogItem _item({
  required String id,
  required String title,
  required String store,
  required PromoCategory category,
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
    description: 'Deskripsi $id',
    targetUrl: 'https://store.example/$id',
    normalPriceIdr: normalPriceIdr,
    salePriceIdr: salePriceIdr,
    startsAtUtc: fixedNow.subtract(const Duration(days: 1)),
  );
}

class _Server {
  final List<Uri> dealRequests = <Uri>[];
  final List<Map<String, String>> dealHeaders = <Map<String, String>>[];
  int storeCalls = 0;
  bool rateLimited = false;
  bool discounted = false;

  late final MockClient client = MockClient((request) async {
    if (request.url.path.endsWith('/stores')) {
      storeCalls++;
      return _json(<Object?>[
        <String, Object?>{
          'storeID': '1',
          'storeName': 'Steam',
          'isActive': 1,
        },
      ]);
    }
    if (request.url.path.endsWith('/deals')) {
      dealRequests.add(request.url);
      dealHeaders.add(request.headers);
      if (rateLimited) {
        return _json(<String, Object?>{}, status: 429);
      }
      if (discounted) {
        return _json(<Object?>[
          <String, Object?>{
            'title': 'Portal Diskon',
            'dealID': 'SALE-1',
            'storeID': '1',
            'gameID': '621',
            'salePrice': '9.99',
            'normalPrice': '19.99',
            'savings': '50.00',
            'steamRatingPercent': '95',
            'steamRatingCount': '800',
            'steamAppID': '621',
            'thumb': 'https://cdn.example/portal-sale.jpg',
            'lastChange': 1798420000,
          },
        ]);
      }
      return _json(<Object?>[
        <String, Object?>{
          'title': 'Portal 2',
          'dealID': 'NORMAL-1',
          'storeID': '1',
          'gameID': '620',
          'salePrice': '19.99',
          'normalPrice': '19.99',
          'savings': '0.00',
          'steamRatingPercent': '98',
          'steamRatingCount': '1000',
          'steamAppID': '620',
          'thumb': 'https://cdn.example/portal.jpg',
          'lastChange': 1798420000,
        },
      ]);
    }
    return _json(<String, Object?>{}, status: 404);
  });
}

Future<AppController> _controller(
  SharedPreferences prefs,
  _Server server,
  DateTime Function() clock, {
  List<CatalogItem>? catalog,
}) async {
  return AppController(
    prefs: prefs,
    catalog: catalog,
    clock: clock,
    repository: CatalogRepository(
      prefs: prefs,
      httpClient: server.client,
      clock: clock,
    ),
    credentialStore: FakeCredentialStore(),
    nativeBridge: FakeNativeBridge(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'query Semua: debounce, onSale=0 + title + User-Agent, harga normal tervalidasi, cache tidak menulis katalog',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final server = _Server();
      DateTime clock() => fixedNow;
      final catalog = <CatalogItem>[
        _item(
          id: 'free-portal',
          title: 'Portal Stories',
          store: 'Steam',
          category: PromoCategory.free,
          salePriceIdr: 0,
        ),
        _item(
          id: 'free-lain',
          title: 'Game Lain',
          store: 'Epic Games Store',
          category: PromoCategory.free,
          salePriceIdr: 0,
        ),
        _item(
          id: 'sale-portal',
          title: 'Portal Sale',
          store: 'GOG',
          category: PromoCategory.sale,
        ),
      ];
      final controller = await _controller(
        prefs,
        server,
        clock,
        catalog: catalog,
      );
      addTearDown(controller.dispose);

      // Dua perubahan cepat hanya memicu satu request setelah debounce.
      controller.setQuery('por');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      controller.setQuery('portal');
      expect(controller.isSearchingNormalPrices, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 420));

      expect(server.dealRequests, hasLength(1));
      final uri = server.dealRequests.single;
      expect(uri.path, '/api/1.0/deals');
      expect(uri.queryParameters['onSale'], '0');
      expect(uri.queryParameters['title'], 'portal');
      final headers = server.dealHeaders.single;
      expect(
        headers['User-Agent'] ?? headers['user-agent'],
        httpUserAgent,
      );

      expect(controller.isSearchingNormalPrices, isFalse);
      expect(controller.normalPriceSearchError, isNull);
      final normal = controller.filteredItems.firstWhere(
        (item) => item.isRegularPrice,
      );
      expect(normal.id, 'cs-620');
      expect(normal.store, 'Steam');
      expect(normal.normalPriceIdr, (19.99 * 16000).round());
      expect(normal.salePriceIdr, normal.normalPriceIdr);
      expect(normal.discountPercent, 0);
      expect(normal.savingsIdr, 0);
      expect(normal.source, 'CheapShark');

      // GamerPower/Epic/katalog lokal ikut disaring query.
      final ids = controller.filteredItems.map((item) => item.id).toList();
      expect(ids, contains('cs-620'));
      expect(ids, contains('free-portal'));
      expect(ids, contains('sale-portal'));
      expect(ids, isNot(contains('free-lain')));
      // Hasil normal tidak ditulis ke cache katalog utama.
      expect(prefs.getString(StorageKeys.catalogCache), isNull);

      // Cache singkat: kembali ke query yang sama tidak memicu request baru.
      controller.setQuery('portal 2');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      controller.setQuery('PORTAL');
      expect(
        controller.filteredItems.any((item) => item.isRegularPrice),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 380));
      expect(server.dealRequests, hasLength(1));

      // Chip Gratis menyingkirkan harga normal dan tidak memicu request.
      controller.togglePromoType(PromoCategory.free);
      expect(
        controller.filteredItems.any((item) => item.isRegularPrice),
        isFalse,
      );
      expect(
        controller.filteredItems.every(
          (item) => item.category == PromoCategory.free,
        ),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 380));
      expect(server.dealRequests, hasLength(1));

      // Kembali ke Semua memakai cache tanpa request baru.
      controller.clearPromoTypes();
      expect(
        controller.filteredItems.any((item) => item.isRegularPrice),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(server.dealRequests, hasLength(1));
    },
  );

  test(
    'query Diskon/Gratis+Diskon memakai onSale=1; Gratis saja tidak memanggil CheapShark',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final server = _Server()..discounted = true;
      DateTime clock() => fixedNow;
      final catalog = <CatalogItem>[
        _item(
          id: 'free-portal',
          title: 'Portal Gratis',
          store: 'Steam',
          category: PromoCategory.free,
          salePriceIdr: 0,
        ),
        _item(
          id: 'sale-portal',
          title: 'Portal Sale',
          store: 'GOG',
          category: PromoCategory.sale,
        ),
        _item(
          id: 'normal-portal',
          title: 'Portal Normal',
          store: 'Steam',
          category: PromoCategory.sale,
          normalPriceIdr: 100000,
          salePriceIdr: 100000,
        ),
      ];
      final controller = await _controller(
        prefs,
        server,
        clock,
        catalog: catalog,
      );
      addTearDown(controller.dispose);

      controller.togglePromoType(PromoCategory.sale);
      controller.setQuery('portal');
      expect(controller.isSearchingSalePrices, isTrue);
      expect(controller.isSearchingNormalPrices, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 420));

      expect(server.dealRequests, hasLength(1));
      final uri = server.dealRequests.single;
      expect(uri.path, '/api/1.0/deals');
      expect(uri.queryParameters['onSale'], '1');
      expect(uri.queryParameters['title'], 'portal');
      final headers = server.dealHeaders.single;
      expect(headers['User-Agent'] ?? headers['user-agent'], httpUserAgent);
      expect(controller.isSearchingSalePrices, isFalse);
      expect(controller.normalPriceSearchError, isNull);

      final saleIds = controller.filteredItems.map((item) => item.id).toList();
      expect(saleIds, contains('cs-621'));
      expect(saleIds, contains('sale-portal'));
      expect(saleIds, isNot(contains('free-portal')));
      expect(saleIds, isNot(contains('normal-portal')));
      final searched = controller.filteredItems.firstWhere(
        (item) => item.id == 'cs-621',
      );
      expect(searched.isDiscountPromo, isTrue);
      expect(searched.store, 'Steam');
      expect(searched.salePriceIdr, (9.99 * 16000).round());
      expect(searched.normalPriceIdr, (19.99 * 16000).round());

      // Gratis + Diskon tetap memakai hasil onSale=1 dan menampilkan item gratis.
      controller.togglePromoType(PromoCategory.free);
      final comboIds = controller.filteredItems
          .map((item) => item.id)
          .toList();
      expect(comboIds, contains('free-portal'));
      expect(comboIds, contains('cs-621'));
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(server.dealRequests, hasLength(1));

      // Gratis saja: tidak ada permintaan CheapShark dan hasil diskon dibersihkan.
      controller.togglePromoType(PromoCategory.sale);
      expect(controller.isSearchingSalePrices, isFalse);
      controller.setQuery('portal gratis');
      await Future<void>.delayed(const Duration(milliseconds: 420));
      expect(server.dealRequests, hasLength(1));
      final freeIds = controller.filteredItems.map((item) => item.id).toList();
      expect(freeIds, contains('free-portal'));
      expect(freeIds, isNot(contains('cs-621')));
      expect(freeIds, isNot(contains('sale-portal')));

      // Kembali ke Gratis+Diskon dengan query baru memakai onSale=1 lagi.
      controller.togglePromoType(PromoCategory.sale);
      controller.setQuery('portal diskon');
      await Future<void>.delayed(const Duration(milliseconds: 420));
      expect(server.dealRequests, hasLength(2));
      expect(server.dealRequests.last.queryParameters['onSale'], '1');
      expect(server.dealRequests.last.queryParameters['title'], 'portal diskon');
      expect(
        controller.filteredItems.map((item) => item.id),
        contains('cs-621'),
      );
    },
  );

  test('429 memakai cooldown default 60 detik sebelum mencoba lagi', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = _Server()..rateLimited = true;
    var now = fixedNow;
    final controller = await _controller(prefs, server, () => now);
    addTearDown(controller.dispose);

    controller.setQuery('pertama');
    await Future<void>.delayed(const Duration(milliseconds: 420));
    expect(server.dealRequests, hasLength(1));
    expect(controller.isSearchingNormalPrices, isFalse);
    expect(controller.normalPriceSearchError, contains('dibatasi'));
    expect(
      controller.filteredItems.any((item) => item.isRegularPrice),
      isFalse,
    );

    // Masih dalam 60 detik: query baru tidak memanggil jaringan.
    now = now.add(const Duration(seconds: 30));
    controller.setQuery('kedua');
    await Future<void>.delayed(const Duration(milliseconds: 420));
    expect(server.dealRequests, hasLength(1));
    expect(controller.normalPriceSearchError, contains('dibatasi'));

    // Lewat 60 detik: request diizinkan lagi.
    now = now.add(const Duration(seconds: 31));
    server.rateLimited = false;
    controller.setQuery('portal');
    await Future<void>.delayed(const Duration(milliseconds: 420));
    expect(server.dealRequests, hasLength(2));
    expect(controller.normalPriceSearchError, isNull);
    expect(
      controller.filteredItems.any((item) => item.isRegularPrice),
      isTrue,
    );
  });
}
