import '../models/account_sync.dart';
import '../models/catalog_item.dart';

enum OwnershipMatchBasis { manual, steamAppId, titleEstimate }

class OwnershipMatch {
  const OwnershipMatch({required this.basis, required this.provider});

  final OwnershipMatchBasis basis;
  final String provider;

  bool get isEstimate => basis == OwnershipMatchBasis.titleEstimate;
}

/// Normalisasi judul untuk pencocokan perkiraan antar-library dan katalog.
String normalizeGameTitle(String input) {
  var value = input.toLowerCase().trim();
  value = value
      .replaceAll('&', ' and ')
      .replaceAll(RegExp(r'[™®©]'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  const suffixes = <String>[
    ' game of the year edition',
    ' goty edition',
    ' complete edition',
    ' definitive edition',
    ' deluxe edition',
    ' ultimate edition',
    ' standard edition',
  ];
  var changed = true;
  while (changed) {
    changed = false;
    for (final suffix in suffixes) {
      if (value.endsWith(suffix)) {
        value = value.substring(0, value.length - suffix.length).trim();
        changed = true;
      }
    }
  }
  return value;
}

/// Matcher murni: manual (itemId) > steamAppId > judul ternormalisasi.
OwnershipMatch? matchOwnedCatalogItem({
  required CatalogItem item,
  required Set<String> manualOwnedIds,
  required Iterable<AccountSyncRecord> libraryRecords,
}) {
  if (manualOwnedIds.contains(item.id)) {
    return const OwnershipMatch(
      basis: OwnershipMatchBasis.manual,
      provider: 'Koleksi',
    );
  }
  final records = libraryRecords.toList(growable: false);
  final appId = item.steamAppId;
  if (appId != null) {
    for (final record in records) {
      for (final game in record.games) {
        if (game.steamAppId == appId) {
          return OwnershipMatch(
            basis: OwnershipMatchBasis.steamAppId,
            provider: record.provider,
          );
        }
      }
    }
  }
  final normalized = normalizeGameTitle(item.title);
  if (normalized.length >= 3) {
    for (final record in records) {
      for (final game in record.games) {
        if (normalizeGameTitle(game.title) == normalized) {
          return OwnershipMatch(
            basis: OwnershipMatchBasis.titleEstimate,
            provider: record.provider,
          );
        }
      }
    }
  }
  return null;
}
