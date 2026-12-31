import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tagzero/models/account_sync.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/account_sync_service.dart';
import 'package:tagzero/services/api/itch_client.dart';
import 'package:tagzero/services/api/steam_client.dart';
import 'package:tagzero/services/native_bridge.dart';
import 'package:tagzero/services/security/credential_store.dart';

class FakeCredentialStore implements CredentialStore {
  final Map<String, String> values = <String, String>{};

  @override
  Future<void> delete(String accountId) async {
    values.remove(accountId);
  }

  @override
  Future<bool> hasCredential(String accountId) async {
    final value = values[accountId];
    return value != null && value.trim().isNotEmpty;
  }

  @override
  Future<String?> read(String accountId) async => values[accountId];

  @override
  Future<void> write(String accountId, String secret) async {
    values[accountId] = secret;
  }
}

class StubAccountSyncService extends AccountSyncService {
  StubAccountSyncService(this._delegate)
    : super(
        credentials: FakeCredentialStore(),
        steam: SteamApiClient(
          MockClient(
            (_) async => http.Response(jsonEncode(<String, Object>{}), 200),
          ),
        ),
        itch: ItchApiClient(
          MockClient(
            (_) async => http.Response(jsonEncode(<String, Object>{}), 200),
          ),
        ),
      );

  final Future<AccountSyncRecord> Function(LinkedAccount account) _delegate;

  @override
  Future<AccountSyncRecord> sync(LinkedAccount account) => _delegate(account);
}

class FakeNativeBridge extends NativeBridge {
  final List<({String text, String? subject})> sharedTexts =
      <({String text, String? subject})>[];
  final List<({String json, String fileName})> sharedBackups =
      <({String json, String fileName})>[];

  @override
  Future<void> shareText(String text, {String? subject}) async {
    sharedTexts.add((text: text, subject: subject));
  }

  @override
  Future<void> shareBackup({
    required String json,
    required String fileName,
  }) async {
    sharedBackups.add((json: json, fileName: fileName));
  }
}

Map<String, Object> steamProfilePlayer({
  String steamId = '76561198000000000',
  String personaName = 'Pemain Uji',
  int visibility = 3,
  String avatar = 'https://cdn.example.test/avatar.jpg',
}) => <String, Object>{
  'response': <String, Object>{
    'players': <Map<String, Object>>[
      <String, Object>{
        'steamid': steamId,
        'personaname': personaName,
        'profileurl': 'https://steamcommunity.com/id/pemain/',
        'avatarfull': avatar,
        'communityvisibilitystate': visibility,
      },
    ],
  },
};

Map<String, Object> steamOwnedResponse({
  int gameCount = 2,
  List<Map<String, Object>>? games,
}) => <String, Object>{
  'response': <String, Object>{
    'game_count': gameCount,
    'games':
        games ??
        <Map<String, Object>>[
          <String, Object>{
            'appid': 10,
            'name': 'Game Pertama',
            'playtime_forever': 120,
          },
          <String, Object>{
            'appid': 20,
            'name': 'Game Kedua',
            'playtime_forever': 90,
          },
        ],
  },
};
