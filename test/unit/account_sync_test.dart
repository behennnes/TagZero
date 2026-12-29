import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tagzero/models/account_sync.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/account_sync_service.dart';
import 'package:tagzero/services/api/itch_client.dart';
import 'package:tagzero/services/api/steam_client.dart';

import '../support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 4);

http.Response jsonResponse(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
);

LinkedAccount steamAccount({String identifier = '76561198000000000'}) =>
    LinkedAccount(
      id: 'acc-steam',
      provider: 'Steam',
      label: 'Steam saya',
      identifier: identifier,
      linkedAtUtc: fixedNow,
      updatedAtUtc: fixedNow,
    );

LinkedAccount itchAccount() => LinkedAccount(
  id: 'acc-itch',
  provider: 'itch.io',
  label: 'itch saya',
  linkedAtUtc: fixedNow,
  updatedAtUtc: fixedNow,
);

AccountSyncService buildService(
  http.Client client,
  FakeCredentialStore store,
) => AccountSyncService(
  credentials: store,
  steam: SteamApiClient(client, clock: () => fixedNow),
  itch: ItchApiClient(client, clock: () => fixedNow),
  clock: () => fixedNow,
);

void main() {
  group('Parser input Steam', () {
    test('membersihkan trailing slash, query, dan fragmen', () {
      final vanity = parseSteamIdentifier(
        'https://steamcommunity.com/id/pemain_uji/?tab=all#library',
      );
      expect(vanity.vanity, 'pemain_uji');
      expect(vanity.steamId64, isNull);

      final profile = parseSteamIdentifier(
        'https://steamcommunity.com/profiles/76561198000000000/?tab=games',
      );
      expect(profile.steamId64, '76561198000000000');
      expect(profile.vanity, isNull);
    });

    test('menerima SteamID64 langsung dan URL tanpa skema', () {
      expect(parseSteamIdentifier('76561198000000000').isSteamId64, isTrue);
      expect(parseSteamIdentifier('steamcommunity.com/id/foo/').vanity, 'foo');
    });
  });

  group('Steam Web API', () {
    test('ID64 langsung tidak memanggil ResolveVanityURL dan menghitung jam', () async {
      final store = FakeCredentialStore()..values['acc-steam'] = 'STEAM-SECRET';
      final requested = <Uri>[];
      final client = MockClient((request) async {
        requested.add(request.url);
        if (request.url.path.contains('ResolveVanityURL')) {
          fail('ResolveVanityURL tidak boleh dipanggil untuk ID64.');
        }
        if (request.url.path.contains('GetPlayerSummaries')) {
          return jsonResponse(steamProfilePlayer());
        }
        if (request.url.path.contains('GetOwnedGames')) {
          expect(request.url.queryParameters['include_appinfo'], '1');
          expect(request.url.queryParameters['include_played_free_games'], '1');
          return jsonResponse(steamOwnedResponse());
        }
        return jsonResponse(<String, Object>{}, status: 404);
      });

      final record = await buildService(client, store).sync(
        steamAccount(
          identifier:
              'https://steamcommunity.com/profiles/76561198000000000/?tab=all',
        ),
      );

      expect(record.status, AccountSyncStatus.synced);
      expect(record.displayName, 'Pemain Uji');
      expect(record.ownedCount, 2);
      expect(record.totalPlaytimeMinutes, 210);
      expect(record.games.map((game) => game.steamAppId), <int>[10, 20]);
      expect(requested, hasLength(2));
      final encoded = jsonEncode(record.toJson());
      expect(encoded, isNot(contains('STEAM-SECRET')));
    });

    test(
      'vanity URL di-resolve lalu visibility != 3 menjadi Profil Privat',
      () async {
        final store = FakeCredentialStore()
          ..values['acc-steam'] = 'STEAM-SECRET';
        final requested = <Uri>[];
        final client = MockClient((request) async {
          requested.add(request.url);
          if (request.url.path.contains('ResolveVanityURL')) {
            return jsonResponse(<String, Object>{
              'response': <String, Object>{
                'success': 1,
                'steamid': '76561198000000000',
              },
            });
          }
          if (request.url.path.contains('GetPlayerSummaries')) {
            return jsonResponse(steamProfilePlayer(visibility: 1));
          }
          fail('GetOwnedGames tidak boleh dipanggil untuk profil privat.');
        });

        final record = await buildService(client, store).sync(
          steamAccount(
            identifier: 'https://steamcommunity.com/id/pemain_uji/?tab=all',
          ),
        );

        expect(requested.first.path, contains('ResolveVanityURL'));
        expect(requested.first.queryParameters['vanityurl'], 'pemain_uji');
        expect(requested, hasLength(2));
        expect(record.status, AccountSyncStatus.profilePrivate);
        expect(record.ownedCount, isNull);
        expect(record.message, contains('tidak publik'));
      },
    );

    test(
      'response GetOwnedGames kosong {} dipetakan ke Profil Privat',
      () async {
        final store = FakeCredentialStore()
          ..values['acc-steam'] = 'STEAM-SECRET';
        final client = MockClient((request) async {
          if (request.url.path.contains('GetPlayerSummaries')) {
            return jsonResponse(steamProfilePlayer());
          }
          if (request.url.path.contains('GetOwnedGames')) {
            return jsonResponse(<String, Object>{
              'response': <String, Object>{},
            });
          }
          return jsonResponse(<String, Object>{}, status: 404);
        });

        final record = await buildService(client, store).sync(steamAccount());
        expect(record.status, AccountSyncStatus.profilePrivate);
        expect(record.message, contains('privat'));
        expect(record.ownedCount, isNull);
      },
    );

    test('API key diredaksi dari pesan error jaringan', () async {
      const secret = 'STEAM-SECRET/+=';
      final store = FakeCredentialStore()..values['acc-steam'] = secret;
      final client = MockClient((request) async {
        throw http.ClientException('gagal ${request.url}', request.url);
      });

      Object? caught;
      try {
        await buildService(client, store).sync(steamAccount());
      } on Object catch (error) {
        caught = error;
      }
      expect(caught, isA<AccountSyncException>());
      final message = (caught! as AccountSyncException).message;
      expect(message, isNot(contains(secret)));
      expect(message, isNot(contains(Uri.encodeQueryComponent(secret))));
    });
  });

  group('itch.io API', () {
    Map<String, Object> keyEntry(String id, String title) => <String, Object>{
      'game': <String, Object>{
        'id': id,
        'title': title,
        'url': 'https://contoh.itch.io/$id',
        'cover_url': 'https://img.example.test/$id.png',
      },
    };

    test('memakai Bearer, tidak berhenti di halaman pendek, dedupe game.id, berhenti saat {}', () async {
      const secret = 'ITCH-SECRET';
      final store = FakeCredentialStore()..values['acc-itch'] = secret;
      final pagesRequested = <int>[];
      final client = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer $secret');
        expect(request.url.toString(), isNot(contains(secret)));
        if (request.url.path == '/profile') {
          return jsonResponse(<String, Object>{
            'user': <String, Object>{
              'id': 7,
              'username': 'pemain_itch',
              'display_name': 'Pemain Itch',
              'url': 'https://pemain-itch.itch.io',
              'cover_url': 'https://img.example.test/cover.png',
            },
          });
        }
        if (request.url.path == '/profile/owned-keys') {
          expect(request.url.queryParameters['per_page'], '50');
          final page = int.parse(request.url.queryParameters['page']!);
          pagesRequested.add(page);
          return switch (page) {
            1 => jsonResponse(<String, Object>{
              'owned_keys': <Object>[
                keyEntry('101', 'Game A'),
                keyEntry('101', 'Game A duplikat'),
                keyEntry('102', 'Game B'),
              ],
            }),
            2 => jsonResponse(<String, Object>{
              'owned_keys': <Object>[keyEntry('103', 'Game C')],
            }),
            3 => jsonResponse(<String, Object>{
              'owned_keys': <String, Object>{},
            }),
            _ => fail('Paginasi berjalan melewati halaman kosong.'),
          };
        }
        return jsonResponse(<String, Object>{}, status: 404);
      });

      final record = await buildService(client, store).sync(itchAccount());
      expect(pagesRequested, <int>[1, 2, 3]);
      expect(record.status, AccountSyncStatus.synced);
      expect(record.displayName, 'Pemain Itch');
      expect(record.ownedCount, 3);
      expect(record.games.map((game) => game.id).toList(), <String>[
        'itch-101',
        'itch-102',
        'itch-103',
      ]);
      expect(record.truncated, isFalse);
    });

    test('owned_keys [] juga dianggap halaman kosong', () async {
      final store = FakeCredentialStore()..values['acc-itch'] = 'ITCH-SECRET';
      var pages = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/profile') {
          return jsonResponse(<String, Object>{
            'user': <String, Object>{'username': 'kosong'},
          });
        }
        pages++;
        return jsonResponse(<String, Object>{'owned_keys': <Object>[]});
      });
      final record = await buildService(client, store).sync(itchAccount());
      expect(pages, 1);
      expect(record.ownedCount, 0);
      expect(record.games, isEmpty);
    });

    test('membatasi paginasi maksimal 20 halaman', () async {
      final store = FakeCredentialStore()..values['acc-itch'] = 'ITCH-SECRET';
      var pages = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/profile') {
          return jsonResponse(<String, Object>{
            'user': <String, Object>{'username': 'banyak'},
          });
        }
        pages++;
        return jsonResponse(<String, Object>{
          'owned_keys': <Object>[keyEntry('$pages', 'Game $pages')],
        });
      });
      final record = await buildService(client, store).sync(itchAccount());
      expect(pages, AccountSyncService.maxItchPages);
      expect(record.truncated, isTrue);
      expect(record.ownedCount, 20);
    });

    test('array errors ditampilkan aman tanpa membocorkan key', () async {
      const secret = 'ITCH-SECRET-XYZ';
      final store = FakeCredentialStore()..values['acc-itch'] = secret;
      final client = MockClient((request) async {
        return jsonResponse(<String, Object>{
          'errors': <String>['API key $secret tidak valid'],
        }, status: 401);
      });

      Object? caught;
      try {
        await buildService(client, store).sync(itchAccount());
      } on Object catch (error) {
        caught = error;
      }
      expect(caught, isA<AccountSyncException>());
      final message = (caught! as AccountSyncException).message;
      expect(message, contains('tidak valid'));
      expect(message, contains('[redacted]'));
      expect(message, isNot(contains(secret)));
    });
  });
}
