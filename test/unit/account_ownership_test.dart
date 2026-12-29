import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/models/account_sync.dart';
import 'package:tagzero/models/catalog_item.dart';
import 'package:tagzero/services/ownership_matcher.dart';

CatalogItem catalogItem({
  String id = 'cs-1',
  String title = 'Game Contoh',
  int? steamAppId,
}) => CatalogItem(
  id: id,
  title: title,
  store: 'Steam',
  platforms: const <String>['PC'],
  promoType: 'Full Game',
  category: PromoCategory.sale,
  description: 'Deskripsi',
  targetUrl: 'https://store.steampowered.com/app/10',
  normalPriceIdr: 100000,
  salePriceIdr: 50000,
  startsAtUtc: DateTime.utc(2026, 12, 20),
  steamAppId: steamAppId,
);

AccountSyncRecord library({required List<SyncedGame> games}) =>
    AccountSyncRecord(
      provider: 'Steam',
      status: AccountSyncStatus.synced,
      lastAttemptAtUtc: DateTime.utc(2026, 12, 29),
      ownedCount: games.length,
      games: games,
    );

void main() {
  test('koleksi manual (itemId) diprioritaskan di atas library', () {
    final match = matchOwnedCatalogItem(
      item: catalogItem(id: 'cs-1', steamAppId: 10),
      manualOwnedIds: <String>{'cs-1'},
      libraryRecords: <AccountSyncRecord>[
        library(
          games: const <SyncedGame>[
            SyncedGame(id: 'steam-10', title: 'Lain', steamAppId: 10),
          ],
        ),
      ],
    );
    expect(match?.basis, OwnershipMatchBasis.manual);
    expect(match?.isEstimate, isFalse);
  });

  test('steamAppId diprioritaskan di atas fallback judul', () {
    final match = matchOwnedCatalogItem(
      item: catalogItem(title: 'Judul Katalog Berbeda', steamAppId: 10),
      manualOwnedIds: const <String>{},
      libraryRecords: <AccountSyncRecord>[
        library(
          games: const <SyncedGame>[
            SyncedGame(
              id: 'steam-10',
              title: 'Judul Library Lain',
              steamAppId: 10,
            ),
          ],
        ),
      ],
    );
    expect(match?.basis, OwnershipMatchBasis.steamAppId);
    expect(match?.provider, 'Steam');
    expect(match?.isEstimate, isFalse);
  });

  test('fallback judul ternormalisasi ditandai sebagai perkiraan', () {
    final match = matchOwnedCatalogItem(
      item: catalogItem(title: 'Celestial  Keep™'),
      manualOwnedIds: const <String>{},
      libraryRecords: <AccountSyncRecord>[
        library(
          games: const <SyncedGame>[
            SyncedGame(
              id: 'steam-99',
              title: 'Celestial Keep - Deluxe Edition',
              steamAppId: 99,
            ),
          ],
        ),
      ],
    );
    expect(match?.basis, OwnershipMatchBasis.titleEstimate);
    expect(match?.isEstimate, isTrue);
  });

  test('judul pendek/tidak cocok tidak menghasilkan false positive', () {
    final match = matchOwnedCatalogItem(
      item: catalogItem(title: 'Go'),
      manualOwnedIds: const <String>{},
      libraryRecords: <AccountSyncRecord>[
        library(
          games: const <SyncedGame>[
            SyncedGame(id: 'steam-1', title: 'Go', steamAppId: 1),
          ],
        ),
      ],
    );
    expect(match, isNull);
  });
}
