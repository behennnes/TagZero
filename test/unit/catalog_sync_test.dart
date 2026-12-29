import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/promo_source.dart';
import 'package:tagzero/services/api/api_support.dart';
import 'package:tagzero/services/catalog_repository.dart';
import 'package:tagzero/state/app_controller.dart';

http.Response jsonResponse(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const <String, String>{},
}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
      ...headers,
    },
  );
}

final Map<String, Object?> gamerPowerBody = <String, Object?>{
  'items': <Object?>[
    <String, Object?>{
      'id': 1,
      'title': 'Live Free',
      'description': 'Promo live.',
      'thumbnail': 'https://cdn.example/live-free.jpg',
      'worth': r'$20.00',
      'open_giveaway_url': 'https://gamerpower.com/claim/1',
      'platforms': 'PC',
      'type': 'Game',
      'published_date': '2026-12-27T00:00:00Z',
      'end_date': 'N/A',
    },
    <String, Object?>{
      'id': 2,
      'title': 'Dup Game (PC) Giveaway',
      'description': 'Duplikat Epic.',
      'worth': r'$10.00',
      'open_giveaway_url': 'https://gamerpower.com/claim/2',
      'platforms': 'PC',
      'type': 'Game',
      'published_date': '2026-12-27T00:00:00Z',
      'end_date': '',
    },
  ],
};

final Map<String, Object?> epicBody = <String, Object?>{
  'data': <String, Object?>{
    'Catalog': <String, Object?>{
      'searchStore': <String, Object?>{
        'elements': <Object?>[
          <String, Object?>{
            'id': 'epic-dup',
            'title': 'Dup Game',
            'description': 'Versi resmi Epic.',
            'offerType': 'BASE_GAME',
            'productSlug': 'dup-game/home',
            'keyImages': <Object?>[
              <String, Object?>{
                'type': 'OfferImageWide',
                'url': 'https://cdn.example/dup.jpg',
              },
            ],
            'currentPrice': <String, Object?>{
              'totalPrice': <String, Object?>{
                'currencyCode': 'USD',
                'originalPrice': 1000,
                'discountPrice': 0,
              },
            },
            'promotions': <String, Object?>{
              'promotionalOffers': <Object?>[
                <String, Object?>{
                  'promotionalOffers': <Object?>[
                    <String, Object?>{
                      'startDate': '2026-12-27T00:00:00Z',
                      'endDate': '2026-12-29T00:00:00Z',
                      'discountSetting': <String, Object?>{
                        'discountPercentage': 0,
                      },
                    },
                  ],
                },
              ],
              'upcomingPromotionalOffers': <Object?>[],
            },
          },
        ],
      },
    },
  },
};

final List<Object?> cheapSharkStores = <Object?>[
  <String, Object?>{'storeID': '1', 'storeName': 'Steam', 'isActive': 1},
];

final List<Object?> cheapSharkDeals = <Object?>[
  <String, Object?>{
    'title': 'Live Sale',
    'dealID': 'DEAL-1',
    'storeID': '1',
    'gameID': 'GAME-1',
    'salePrice': '10.00',
    'normalPrice': '20.00',
    'savings': '50.00',
    'metacriticScore': '80',
    'steamRatingPercent': '90',
    'steamRatingCount': '100',
    'thumb': 'https://cdn.example/sale.jpg',
    'lastChange': 1798420000,
  },
];

class TestServer {
  bool offline = false;
  bool cheapSharkDown = false;
  bool epicDown = false;
  bool frankfurterDown = false;
  bool gamerPowerEmpty = false;
  int gamerPowerCalls = 0;
  int cheapSharkStoreCalls = 0;
  int cheapSharkDealCalls = 0;
  int frankfurterCalls = 0;

  late final MockClient client = MockClient((request) async {
    if (offline) throw http.ClientException('offline');
    final host = request.url.host;
    if (host == 'www.gamerpower.com') {
      gamerPowerCalls++;
      if (gamerPowerEmpty) return jsonResponse(<Object?>[]);
      return jsonResponse(gamerPowerBody['items']);
    }
    if (host == 'store-site-backend-static.ak.epicgames.com') {
      if (epicDown) return jsonResponse(<String, Object?>{}, status: 503);
      return jsonResponse(epicBody);
    }
    if (host == 'www.cheapshark.com') {
      if (cheapSharkDown) {
        return http.Response(
          'limited',
          429,
          headers: <String, String>{'retry-after': '90'},
        );
      }
      if (request.url.path.endsWith('/stores')) {
        cheapSharkStoreCalls++;
        return jsonResponse(cheapSharkStores);
      }
      cheapSharkDealCalls++;
      return jsonResponse(
        cheapSharkDeals,
        headers: <String, String>{'x-total-page-count': '1'},
      );
    }
    if (host == 'api.frankfurter.dev') {
      frankfurterCalls++;
      if (frankfurterDown) throw http.ClientException('fx offline');
      return jsonResponse(<String, Object?>{'rate': 16000});
    }
    return jsonResponse(<String, Object?>{}, status: 404);
  });
}

CatalogRepository repositoryFor(
  SharedPreferences prefs,
  TestServer server,
  DateTime Function() clock,
) {
  return CatalogRepository(
    prefs: prefs,
    httpClient: server.client,
    clock: clock,
  );
}

void main() {
  final fixedNow = DateTime.utc(2026, 12, 28, 3);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('cache live dipakai utuh saat offline tanpa tercampur seed', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = TestServer();
    DateTime clock() => fixedNow;
    final controller = AppController(
      prefs: prefs,
      clock: clock,
      repository: repositoryFor(prefs, server, clock),
    );
    await controller.refreshCatalog();

    expect(controller.isOffline, isFalse);
    expect(controller.lastSyncUtc, fixedNow);
    expect(controller.usdIdrRate.rate, 16000);
    expect(controller.usdIdrRate.isFallback, isFalse);
    expect(controller.catalog.map((item) => item.id).toSet(), <String>{
      'gp-1',
      'epic-epic-dup',
      'cs-GAME-1',
    });
    expect(
      controller.catalog.any((item) => item.id.startsWith('free-')),
      isFalse,
    );
    expect(
      controller.catalog.any((item) => item.id.startsWith('sale-')),
      isFalse,
    );
    expect(prefs.getString(StorageKeys.catalogCache), isNotNull);

    // Buka ulang aplikasi saat offline: cache langsung tersedia.
    server.offline = true;
    final reopened = AppController(
      prefs: prefs,
      clock: clock,
      repository: repositoryFor(prefs, server, clock),
    );
    expect(reopened.catalog.map((item) => item.id).toSet(), <String>{
      'gp-1',
      'epic-epic-dup',
      'cs-GAME-1',
    });
    expect(reopened.isOffline, isFalse);

    await reopened.refreshCatalog();
    expect(reopened.isOffline, isTrue);
    expect(reopened.lastSyncUtc, fixedNow);
    expect(reopened.usingSeedFree, isFalse);
    expect(reopened.usingSeedSale, isFalse);
    expect(reopened.catalog.map((item) => item.id).toSet(), <String>{
      'gp-1',
      'epic-epic-dup',
      'cs-GAME-1',
    });
    final reopenedStatus = reopened.sourceStatus(PromoSource.gamerPower);
    expect(reopenedStatus?.state, SourceSyncState.cached);
    expect(reopenedStatus?.error?.kind, ApiFailureKind.network);
  });

  test(
    'fallback seed per feed: Gratis live, Diskon seed saat CheapShark 429',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final server = TestServer()
        ..cheapSharkDown = true
        ..epicDown = true;
      DateTime clock() => fixedNow;
      final controller = AppController(
        prefs: prefs,
        clock: clock,
        repository: repositoryFor(prefs, server, clock),
      );
      await controller.refreshCatalog();

      expect(controller.isOffline, isFalse);
      expect(controller.usingSeedFree, isFalse);
      expect(controller.usingSeedSale, isTrue);
      final freeItems = controller.catalog
          .where((item) => item.category == PromoCategory.free)
          .toList();
      final saleItems = controller.catalog
          .where((item) => item.category == PromoCategory.sale)
          .toList();
      expect(freeItems.map((item) => item.id), <String>['gp-1', 'gp-2']);
      expect(saleItems, isNotEmpty);
      expect(saleItems.every((item) => item.id.startsWith('sale-')), isTrue);
      final status = controller.sourceStatus(PromoSource.cheapShark)!;
      expect(status.state, SourceSyncState.failed);
      expect(status.error?.kind, ApiFailureKind.rateLimited);
      expect(status.error?.retryAfter, const Duration(seconds: 90));
    },
  );

  test(
    '429 parsial mempertahankan cache Diskon tanpa mencampur seed',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final server = TestServer();
      DateTime clock() => fixedNow;
      final controller = AppController(
        prefs: prefs,
        clock: clock,
        repository: repositoryFor(prefs, server, clock),
      );
      await controller.refreshCatalog();
      final cachedSale = controller.catalog.firstWhere(
        (item) => item.category == PromoCategory.sale,
      );
      expect(cachedSale.targetUrl, contains('dealID=DEAL-1'));

      server.cheapSharkDown = true;
      await controller.refreshCatalog();

      final status = controller.sourceStatus(PromoSource.cheapShark)!;
      expect(status.state, SourceSyncState.cached);
      expect(status.error?.kind, ApiFailureKind.rateLimited);
      expect(controller.isOffline, isFalse);
      expect(controller.usingSeedSale, isFalse);
      final saleItems = controller.catalog
          .where((item) => item.category == PromoCategory.sale)
          .toList();
      expect(saleItems, hasLength(1));
      expect(saleItems.single.id, 'cs-GAME-1');
      expect(saleItems.single.targetUrl, contains('dealID=DEAL-1'));
    },
  );

  test('tanpa cache dan semua offline: kedua feed memakai seed', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = TestServer()..offline = true;
    DateTime clock() => fixedNow;
    final controller = AppController(
      prefs: prefs,
      clock: clock,
      repository: repositoryFor(prefs, server, clock),
    );
    await controller.refreshCatalog();

    expect(controller.isOffline, isTrue);
    expect(controller.usingSeedFree, isTrue);
    expect(controller.usingSeedSale, isTrue);
    expect(controller.catalog, hasLength(36));
    expect(
      controller.catalog.every(
        (item) => item.id.startsWith('free-') || item.id.startsWith('sale-'),
      ),
      isTrue,
    );
    expect(controller.usdIdrRate.isFallback, isTrue);
    expect(controller.usdIdrRate.rate, CatalogSyncConfig.fallbackUsdToIdr);
  });

  test('cache kurs 12 jam dan daftar toko 24 jam dihormati', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = TestServer();
    var now = fixedNow;
    final repo = repositoryFor(prefs, server, () => now);

    final first = await repo.refresh();
    expect(first.rate.rate, 16000);
    expect(server.frankfurterCalls, 1);
    expect(server.cheapSharkStoreCalls, 1);
    expect(server.cheapSharkDealCalls, 1);

    now = fixedNow.add(const Duration(hours: 1));
    await repo.refresh();
    expect(server.frankfurterCalls, 1);
    expect(server.cheapSharkStoreCalls, 1);
    expect(server.cheapSharkDealCalls, 2);

    now = fixedNow.add(const Duration(hours: 13));
    server.frankfurterDown = true;
    final stale = await repo.refresh();
    expect(stale.rate.rate, 16000);
    expect(stale.rate.isStale, isTrue);
    expect(stale.rate.isFallback, isFalse);

    now = fixedNow.add(const Duration(hours: 25));
    server.frankfurterDown = false;
    await repo.refresh();
    expect(server.cheapSharkStoreCalls, 2);
  });

  test('feed live sukses kosong tidak jatuh kembali ke seed katalog', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = TestServer()
      ..gamerPowerEmpty = true
      ..epicDown = true;
    DateTime clock() => fixedNow;
    final controller = AppController(
      prefs: prefs,
      clock: clock,
      repository: repositoryFor(prefs, server, clock),
    );
    await controller.refreshCatalog();

    expect(controller.isOffline, isFalse);
    expect(controller.usingSeedFree, isFalse);
    expect(controller.usingSeedSale, isFalse);
    expect(
      controller.catalog.any((item) => item.category == PromoCategory.free),
      isFalse,
    );
    final status = controller.sourceStatus(PromoSource.gamerPower);
    expect(status?.state, SourceSyncState.updated);
    expect(status?.itemCount, 0);

    // Cache kosong tetap otoritatif saat dibuka ulang, termasuk ketika offline.
    server.offline = true;
    final reopened = AppController(
      prefs: prefs,
      clock: clock,
      repository: repositoryFor(prefs, server, clock),
    );
    expect(reopened.usingSeedFree, isFalse);
    await reopened.refreshCatalog();
    expect(reopened.usingSeedFree, isFalse);
    expect(
      reopened.catalog.any((item) => item.category == PromoCategory.free),
      isFalse,
    );
  });

  test('kurs default dipakai sebagai estimasi hanya tanpa cache', () async {
    final prefs = await SharedPreferences.getInstance();
    final server = TestServer()..offline = true;
    final repo = repositoryFor(prefs, server, () => fixedNow);
    final result = await repo.refresh();
    expect(result.rate.isFallback, isTrue);
    expect(result.rate.rate, CatalogSyncConfig.fallbackUsdToIdr);
    expect(result.anyPrimarySuccess, isFalse);
  });
}
