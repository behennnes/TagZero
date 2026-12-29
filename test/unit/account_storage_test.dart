import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/filter_preset.dart';
import 'package:tagzero/models/filter_state.dart';
import 'package:tagzero/services/account_sync_service.dart';
import 'package:tagzero/services/api/itch_client.dart';
import 'package:tagzero/services/api/steam_client.dart';
import 'package:tagzero/services/backup_codec.dart';
import 'package:tagzero/state/app_controller.dart';

import '../support/fakes.dart';

final DateTime fixedNow = DateTime.utc(2026, 12, 29, 5);

http.Response jsonResponse(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: <String, String>{'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'secret dan cache library tidak pernah masuk Backup JSON schema v1',
    () async {
      const secret = 'STEAM-RAHASIA-XYZ';
      final prefs = await SharedPreferences.getInstance();
      final store = FakeCredentialStore();
      final client = MockClient((request) async {
        if (request.url.path.contains('GetPlayerSummaries')) {
          return jsonResponse(steamProfilePlayer());
        }
        if (request.url.path.contains('GetOwnedGames')) {
          return jsonResponse(
            steamOwnedResponse(
              gameCount: 1,
              games: <Map<String, Object>>[
                <String, Object>{
                  'appid': 4242,
                  'name': 'Judul Library Tersembunyi',
                  'playtime_forever': 120,
                },
              ],
            ),
          );
        }
        return jsonResponse(<String, Object>{});
      });
      final service = AccountSyncService(
        credentials: store,
        steam: SteamApiClient(client, clock: () => fixedNow),
        itch: ItchApiClient(client, clock: () => fixedNow),
        clock: () => fixedNow,
      );
      final controller = AppController(
        prefs: prefs,
        clock: () => fixedNow,
        credentialStore: store,
        accountSyncService: service,
      );
      final account = controller.addLinkedAccount(
        provider: 'Steam',
        label: 'Steam utama',
        identifier: '76561198000000000',
        note: 'Catatan lokal',
      );
      await controller.saveCredential(account.id, secret);
      final record = await controller.syncAccount(account.id);
      expect(record?.status.id, 'synced');

      final backupJson = controller.encodeBackup();
      final backup = jsonDecode(backupJson) as Map<String, dynamic>;
      expect(backup.keys.toSet(), BackupCodec.topLevelKeys.toSet());
      expect(backup['schemaVersion'], 1);
      expect(backupJson, isNot(contains(secret)));
      expect(backupJson, isNot(contains('Judul Library Tersembunyi')));
      expect(backupJson, isNot(contains('4242')));
      expect(backupJson, isNot(contains('Catatan lokal')));
      expect(backupJson, isNot(contains('76561198000000000')));
      final exportedAccount =
          (backup['linkedAccounts'] as List<dynamic>).single
              as Map<String, dynamic>;
      expect(exportedAccount.keys.toSet(), <String>{
        'id',
        'provider',
        'label',
        'linkedAtUtc',
        'updatedAtUtc',
      });

      final cacheRaw = prefs.getString(StorageKeys.accountSyncCache) ?? '';
      expect(cacheRaw, contains('Judul Library Tersembunyi'));
      expect(cacheRaw, isNot(contains(secret)));
      expect(store.values[account.id], secret);

      // Cache lokal tetap tersedia saat controller dibuka ulang tanpa jaringan.
      final reopened = AppController(
        prefs: prefs,
        clock: () => fixedNow,
        credentialStore: store,
        accountSyncService: service,
      );
      expect(reopened.linkedAccounts.single.identifier, '76561198000000000');
      expect(reopened.linkedAccounts.single.note, 'Catatan lokal');
      expect(reopened.syncRecordFor(account.id)?.ownedCount, 1);
      expect(
        reopened.syncRecordFor(account.id)?.games.single.title,
        'Judul Library Tersembunyi',
      );
    },
  );

  test(
    'Replace membersihkan seluruh key dan cache sinkronisasi lokal',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = FakeCredentialStore();
      final controller = AppController(
        prefs: prefs,
        clock: () => fixedNow,
        credentialStore: store,
      );
      final account = controller.addLinkedAccount(
        provider: 'itch.io',
        label: 'itch',
      );
      await controller.saveCredential(account.id, 'ITCH-SECRET');
      expect(store.values, isNotEmpty);

      final emptyBackup = BackupData(
        exportedAtUtc: fixedNow,
        appVersion: AppInfo.version,
        wishlist: const [],
        cart: const [],
        owned: const [],
        linkedAccounts: const [],
        filters: <PromoCategory, FilterState>{
          for (final category in PromoCategory.values)
            category: FilterState.empty(),
        },
        sorts: <PromoCategory, SortOption>{
          for (final category in PromoCategory.values)
            category: SortOption.defaultFor(category),
        },
        presets: const <FilterPreset>[],
      );
      await controller.applyBackup(emptyBackup, BackupApplyMode.replace);

      expect(controller.linkedAccounts, isEmpty);
      expect(controller.isCredentialConnected(account.id), isFalse);
      expect(controller.syncRecordFor(account.id), isNull);
      expect(store.values, isEmpty);
    },
  );
}
