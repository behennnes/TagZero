import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/promo_source.dart';
import 'package:tagzero/services/api/api_support.dart';
import 'package:tagzero/services/api/cheap_shark_client.dart';
import 'package:tagzero/services/api/epic_games_client.dart';
import 'package:tagzero/services/api/frankfurter_client.dart';
import 'package:tagzero/services/api/gamer_power_client.dart';
import 'package:tagzero/services/api/promo_merge.dart';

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

void main() {
  final now = DateTime.utc(2026, 12, 28, 3);

  group('GamerPowerClient', () {
    test(
      'memetakan field, end_date N/A menjadi null, dan URL gambar aman',
      () async {
        final client = MockClient((request) async {
          expect(request.method, 'GET');
          expect(
            request.url.toString(),
            'https://www.gamerpower.com/api/giveaways',
          );
          return jsonResponse(<Object?>[
            <String, Object?>{
              'id': 7,
              'title': 'Alpha <b>Giveaway</b>',
              'description': '<p>Klaim &amp; simpan.</p>',
              'thumbnail': 'http://cdn.example/a.jpg',
              'image': 'https://cdn.example/a-large.jpg',
              'worth': r'$19.99',
              'open_giveaway_url': 'https://store.example/claim/7',
              'platforms': 'PC, Android',
              'type': 'Game',
              'published_date': '2026-12-27T00:00:00Z',
              'end_date': 'N/A',
              'status': 'Active',
              'users': 1200,
            },
            <String, Object?>{
              'id': 8,
              'title': 'Tanpa URL',
              'end_date': '',
              'open_giveaway_url': 'http://insecure.example/claim',
            },
          ]);
        });
        final promos = await GamerPowerClient(
          client,
          clock: () => now,
        ).fetchGiveaways();

        expect(promos, hasLength(1));
        final promo = promos.single;
        expect(promo.id, 'gp-7');
        expect(promo.title, 'Alpha Giveaway');
        expect(promo.description, 'Klaim & simpan.');
        expect(promo.endsAtUtc, isNull);
        expect(promo.normalPriceUsd, 19.99);
        expect(promo.salePriceUsd, 0);
        expect(promo.category, PromoCategory.free);
        expect(promo.platforms, <String>['PC', 'Android']);
        expect(promo.promoType, 'Full Game');
        expect(promo.startsAtUtc, DateTime.utc(2026, 12, 27));
        expect(promo.imageUrl, 'https://cdn.example/a-large.jpg');
        expect(promo.source, PromoSource.gamerPower);
      },
    );

    test(
      'end_date string kosong tetap null dan promo kedaluwarsa dilewati',
      () async {
        final client = MockClient((_) async {
          return jsonResponse(<Object?>[
            <String, Object?>{
              'id': 1,
              'title': 'Masih aktif',
              'open_giveaway_url': 'https://store.example/1',
              'platforms': 'PC',
              'published_date': '2026-12-27T00:00:00Z',
              'end_date': '',
              'worth': 'N/A',
            },
            <String, Object?>{
              'id': 2,
              'title': 'Sudah lewat',
              'open_giveaway_url': 'https://store.example/2',
              'platforms': 'PC',
              'published_date': '2026-12-20T00:00:00Z',
              'end_date': '2026-12-27T00:00:00Z',
            },
          ]);
        });
        final promos = await GamerPowerClient(
          client,
          clock: () => now,
        ).fetchGiveaways();
        expect(promos.map((promo) => promo.id), <String>['gp-1']);
        expect(promos.single.endsAtUtc, isNull);
        expect(promos.single.normalPriceUsd, 0);
      },
    );
  });

  group('CheapSharkClient', () {
    const storesBody = <Object?>[
      <String, Object?>{'storeID': '1', 'storeName': 'Steam', 'isActive': 1},
      <String, Object?>{'storeID': '2', 'storeName': 'GOG', 'isActive': 1},
    ];

    test(
      'mengirim User-Agent di semua request, join toko, dan query lengkap',
      () async {
        final seenUserAgents = <String>[];
        final client = MockClient((request) async {
          seenUserAgents.add(request.headers['User-Agent'] ?? '');
          if (request.url.path.endsWith('/stores')) {
            return jsonResponse(storesBody);
          }
          expect(request.url.path, endsWith('/deals'));
          final q = request.url.queryParameters;
          expect(q['pageNumber'], '2');
          expect(q['pageSize'], '60');
          expect(q['storeID'], '1');
          expect(q['sortBy'], 'Deal Rating');
          expect(q['desc'], '1');
          expect(q['lowerPrice'], '5');
          expect(q['upperPrice'], '30');
          expect(q['metacritic'], '70');
          expect(q['steamRating'], '80');
          expect(q['minimumReviewCount'], '50');
          expect(q['maxAge'], '30');
          expect(q['title'], 'Portal');
          expect(q['exact'], '0');
          expect(q['AAA'], '1');
          expect(q['steamworks'], '1');
          expect(q['onSale'], '1');
          return jsonResponse(
            <Object?>[
              <String, Object?>{
                'title': 'Portal',
                'dealID': 'OLD-DEAL',
                'storeID': '1',
                'gameID': 'game-1',
                'salePrice': '9.99',
                'normalPrice': '19.99',
                'savings': '50.025',
                'metacriticScore': '90',
                'steamRatingPercent': '95',
                'steamRatingCount': '1000',
                'thumb': 'https://cdn.example/portal.jpg',
                'lastChange': 1798420000,
              },
              <String, Object?>{
                'title': 'Portal',
                'dealID': 'NEW-DEAL',
                'storeID': '1',
                'gameID': 'game-1',
                'salePrice': '4.99',
                'normalPrice': '19.99',
                'savings': '75.04',
                'metacriticScore': '91',
                'steamRatingPercent': '96',
                'steamRatingCount': '1001',
                'thumb': 'https://cdn.example/portal-new.jpg',
                'lastChange': 1798421000,
              },
              <String, Object?>{
                'title': 'Broken price',
                'dealID': 'BAD',
                'storeID': '2',
                'gameID': 'game-2',
                'salePrice': 'N/A',
                'normalPrice': '10',
              },
            ],
            headers: <String, String>{'X-Total-Page-Count': '4'},
          );
        });
        final cheap = CheapSharkClient(client, clock: () => now);
        final stores = await cheap.fetchStores();
        final page = await cheap.fetchDeals(
          stores: stores,
          pageNumber: 2,
          pageSize: 999,
          storeID: '1',
          sortBy: 'Deal Rating',
          desc: true,
          lowerPrice: 5,
          upperPrice: 30,
          metacritic: 70,
          steamRating: 80,
          minimumReviewCount: 50,
          maxAge: 30,
          title: 'Portal',
          exact: false,
          aaa: true,
          steamworks: true,
          onSale: true,
        );

        expect(seenUserAgents, hasLength(2));
        expect(
          seenUserAgents,
          everyElement('TagZero/1.0 (+https://github.com/behennnes/TagZero)'),
        );
        expect(page.totalPageCount, 4);
        expect(page.items, hasLength(1));
        final deal = page.items.single;
        expect(deal.id, 'cs-game-1');
        expect(deal.store, 'Steam');
        expect(deal.normalPriceUsd, 19.99);
        expect(deal.salePriceUsd, 4.99);
        expect(deal.ratingPercent, 96);
        expect(deal.reviewCount, 1001);
        expect(deal.metacriticScore, 91);
        expect(
          deal.targetUrl,
          'https://www.cheapshark.com/redirect?dealID=NEW-DEAL',
        );
        expect(deal.source, PromoSource.cheapShark);
        expect(deal.category, PromoCategory.sale);
      },
    );

    test('HTTP 429 membaca Retry-After sebagai durasi tenang', () async {
      final client = MockClient((_) async {
        return http.Response(
          'rate limited',
          429,
          headers: <String, String>{'retry-after': '120'},
        );
      });
      final cheap = CheapSharkClient(client, clock: () => now);
      await expectLater(
        cheap.fetchDeals(),
        throwsA(
          isA<ApiException>()
              .having((error) => error.kind, 'kind', ApiFailureKind.rateLimited)
              .having(
                (error) => error.retryAfter,
                'retryAfter',
                const Duration(minutes: 2),
              ),
        ),
      );
    });
  });

  group('FrankfurterClient', () {
    test('v2 sukses membaca field rate tanpa memanggil v1', () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        return jsonResponse(<String, Object?>{
          'date': '2026-12-28',
          'base': 'USD',
          'quote': 'IDR',
          'rate': 18429,
        });
      });
      final rate = await FrankfurterClient(
        client,
        clock: () => now,
      ).fetchUsdIdr();
      expect(rate, 18429.0);
      expect(paths, <String>['/v2/rate/usd/idr']);
    });

    test('schema v2 berbeda memicu fallback v1 rates.IDR', () async {
      final urls = <Uri>[];
      final client = MockClient((request) async {
        urls.add(request.url);
        if (request.url.path.startsWith('/v2/')) {
          return jsonResponse(<String, Object?>{
            'base': 'USD',
            'rates': <String, Object?>{'IDR': 1},
          });
        }
        return jsonResponse(<String, Object?>{
          'base': 'USD',
          'rates': <String, Object?>{'IDR': 16234.5},
        });
      });
      final rate = await FrankfurterClient(
        client,
        clock: () => now,
      ).fetchUsdIdr();
      expect(rate, 16234.5);
      expect(urls, hasLength(2));
      expect(urls.first.path, '/v2/rate/usd/idr');
      expect(urls.last.path, '/v1/latest');
      expect(urls.last.queryParameters, <String, String>{
        'base': 'USD',
        'symbols': 'IDR',
      });
    });
  });

  group('EpicGamesClient dan deduplikasi', () {
    Map<String, Object?> epicElement({
      required String id,
      required String title,
      required String start,
      required String end,
      int discount = 0,
      bool upcoming = false,
    }) {
      final offerGroup = <String, Object?>{
        'promotionalOffers': <Object?>[
          <String, Object?>{
            'startDate': start,
            'endDate': end,
            'discountSetting': <String, Object?>{
              'discountPercentage': discount,
            },
          },
        ],
      };
      return <String, Object?>{
        'id': id,
        'title': title,
        'description': '<p>Game seru</p>',
        'offerType': 'BASE_GAME',
        'productSlug': 'slug-$id/home',
        'keyImages': <Object?>[
          <String, Object?>{
            'type': 'OfferImageWide',
            'url': 'https://cdn.example/$id.jpg',
          },
        ],
        'currentPrice': <String, Object?>{
          'totalPrice': <String, Object?>{
            'currencyCode': 'USD',
            'originalPrice': 1999,
            'discountPrice': 0,
          },
        },
        'promotions': <String, Object?>{
          'promotionalOffers': upcoming ? <Object?>[] : <Object?>[offerGroup],
          'upcomingPromotionalOffers': upcoming
              ? <Object?>[offerGroup]
              : <Object?>[],
        },
      };
    }

    test(
      'membaca promo aktif dan mendatang, melewati diskon bukan gratis',
      () async {
        final client = MockClient((_) async {
          return jsonResponse(<String, Object?>{
            'data': <String, Object?>{
              'Catalog': <String, Object?>{
                'searchStore': <String, Object?>{
                  'elements': <Object?>[
                    epicElement(
                      id: 'active',
                      title: 'Active Game',
                      start: '2026-12-27T15:00:00Z',
                      end: '2026-12-29T15:00:00Z',
                    ),
                    epicElement(
                      id: 'upcoming',
                      title: 'Upcoming Game',
                      start: '2026-12-29T15:00:00Z',
                      end: '2027-01-05T15:00:00Z',
                      upcoming: true,
                    ),
                    epicElement(
                      id: 'paid',
                      title: 'Not Free',
                      start: '2026-12-27T15:00:00Z',
                      end: '2026-12-29T15:00:00Z',
                      discount: 50,
                    ),
                    <String, Object?>{'title': 'Broken'},
                  ],
                },
              },
            },
          });
        });
        final promos = await EpicGamesClient(
          client,
          clock: () => now,
        ).fetchFreeGames();
        expect(promos.map((promo) => promo.id), <String>[
          'epic-active',
          'epic-upcoming',
        ]);
        expect(promos.first.title, 'Active Game');
        expect(promos.first.description, 'Game seru');
        expect(promos.first.normalPriceUsd, 19.99);
        expect(
          promos.first.targetUrl,
          'https://store.epicgames.com/en-US/p/slug-active',
        );
        expect(promos.first.imageUrl, 'https://cdn.example/active.jpg');
      },
    );

    test('dedupe Epic vs GamerPower membersihkan akhiran judul umum', () {
      SourcePromo promo({
        required String id,
        required String title,
        required PromoSource source,
        required List<String> platforms,
      }) {
        return SourcePromo(
          id: id,
          title: title,
          store: source.label,
          platforms: platforms,
          promoType: 'Full Game',
          category: PromoCategory.free,
          description: 'x',
          targetUrl: 'https://example.com/$id',
          normalPriceUsd: 10,
          salePriceUsd: 0,
          startsAtUtc: now,
          source: source,
        );
      }

      final gamerPower = <SourcePromo>[
        promo(
          id: 'gp-1',
          title: 'Celestial Keep (Epic Games) - Free Giveaway',
          source: PromoSource.gamerPower,
          platforms: const <String>['PC'],
        ),
        promo(
          id: 'gp-2',
          title: 'Celestial Keep Giveaway',
          source: PromoSource.gamerPower,
          platforms: const <String>['Android'],
        ),
        promo(
          id: 'gp-3',
          title: 'Unik (PC)',
          source: PromoSource.gamerPower,
          platforms: const <String>['PC'],
        ),
      ];
      final epic = <SourcePromo>[
        promo(
          id: 'epic-1',
          title: 'Celestial Keep',
          source: PromoSource.epicGames,
          platforms: const <String>['PC'],
        ),
      ];
      final merged = dedupeEpicAgainstGamerPower(
        gamerPower: gamerPower,
        epicGames: epic,
      );
      expect(merged.gamerPower.map((item) => item.id), <String>[
        'gp-2',
        'gp-3',
      ]);
      expect(merged.epicGames.single.id, 'epic-1');
    });
  });
}
