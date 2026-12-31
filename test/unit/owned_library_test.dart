import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/models/account_sync.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/models/store_platform.dart';
import 'package:tagzero/models/user_models.dart';
import 'package:tagzero/services/owned_library.dart';

AccountSyncRecord _record(String provider, List<SyncedGame> games) {
  return AccountSyncRecord(
    provider: provider,
    status: AccountSyncStatus.synced,
    lastAttemptAtUtc: DateTime.utc(2026, 12, 29),
    ownedCount: games.length,
    games: games,
  );
}

UserGameEntry _manual(
  String id,
  String title, {
  String store = 'Steam',
  int? steamAppId,
}) {
  return UserGameEntry(
    itemId: id,
    title: title,
    store: store,
    platforms: const <String>['PC'],
    promoType: 'Full Game',
    category: PromoCategory.sale,
    targetUrl: 'https://store.example/$id',
    normalPriceIdr: 100000,
    salePriceIdr: 50000,
    addedAtUtc: DateTime.utc(2026, 12, 20),
    updatedAtUtc: DateTime.utc(2026, 12, 21),
    steamAppId: steamAppId,
  );
}

void main() {
  test('dedup per platform: Steam pakai steamAppId lalu judul, sync diprioritaskan', () {
    final library = buildOwnedGameLibrary(
      libraryRecords: <AccountSyncRecord>[
        _record('Steam', const <SyncedGame>[
          SyncedGame(
            id: 's-1',
            title: 'Portal 2',
            playtimeMinutes: 120,
            steamAppId: 620,
          ),
          SyncedGame(id: 's-2', title: 'Half-Life 2', steamAppId: 220),
        ]),
        _record('itch.io', const <SyncedGame>[
          SyncedGame(id: 'i-1', title: 'Celeste'),
        ]),
      ],
      manualEntries: <UserGameEntry>[
        // App ID sama dengan sync Steam, judul berbeda.
        _manual('m-1', 'Portal 2 Deluxe', steamAppId: 620),
        // Tanpa app ID tetapi judul sama setelah suffix edition dinormalisasi.
        _manual('m-2', 'Portal 2 GOTY Edition', steamAppId: null),
        // Platform sama, judul sama dengan sync itch.io.
        _manual('m-3', 'celeste', store: 'itch.io'),
        // Platform lain dengan judul sama tetap dianggap game berbeda.
        _manual('m-4', 'Celeste', store: 'Steam'),
        // Entri manual unik tetap masuk.
        _manual('m-5', 'Hades', steamAppId: 1145360),
      ],
    );

    expect(
      library.map((game) => '${game.provider}:${game.title}').toList(),
      <String>[
        'Steam:Portal 2',
        'Steam:Half-Life 2',
        'itch.io:Celeste',
        'Steam:Celeste',
        'Steam:Hades',
      ],
    );
    final portal = library.first;
    expect(portal.isManual, isFalse);
    expect(portal.playtimeMinutes, 120);
    expect(portal.steamAppId, 620);
    expect(portal.platform, BookmarkPlatform.steam);
    final manual = library.last;
    expect(manual.isManual, isTrue);
    expect(manual.manualEntry?.itemId, 'm-5');
  });

  test('dedup judul tanpa app ID dan urutan manual stabil', () {
    final library = buildOwnedGameLibrary(
      libraryRecords: <AccountSyncRecord>[
        _record('Steam', const <SyncedGame>[
          SyncedGame(id: 's-1', title: 'Hollow Knight'),
          SyncedGame(id: 's-2', title: 'hollow knight'),
        ]),
      ],
      manualEntries: <UserGameEntry>[
        _manual('m-1', 'HOLLOW KNIGHT'),
        _manual('m-2', 'Ori and the Blind Forest'),
        _manual('m-3', 'ori and the blind forest'),
      ],
    );

    expect(
      library.map((game) => game.title).toList(),
      <String>[
        'Hollow Knight',
        'Ori and the Blind Forest',
      ],
    );
    expect(library.every((game) => !game.isManual), isFalse);
  });
}
