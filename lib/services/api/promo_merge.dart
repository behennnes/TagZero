import '../../models/promo_source.dart';
import 'api_support.dart';

String promoDedupeKey(SourcePromo promo) {
  final title = normalizePromoTitle(promo.title);
  final platforms =
      promo.platforms.map((value) => value.toLowerCase()).toSet().toList()
        ..sort();
  return '$title|${platforms.join(',')}';
}

/// Menghapus entri GamerPower yang sudah diwakili Epic Games Store.
///
/// Judul dinormalisasi lebih dulu (mis. `(Epic Games)`, `(PC)`, `Giveaway`),
/// lalu dicocokkan bersama platform agar game berbeda dengan judul mirip tidak
/// ikut terhapus. Data Epic resmi selalu diprioritaskan.
({List<SourcePromo> gamerPower, List<SourcePromo> epicGames})
dedupeEpicAgainstGamerPower({
  required List<SourcePromo> gamerPower,
  required List<SourcePromo> epicGames,
}) {
  final epicKeys = epicGames.map(promoDedupeKey).toSet();
  final filtered = <SourcePromo>[];
  final seen = <String>{};
  for (final promo in gamerPower) {
    final key = promoDedupeKey(promo);
    if (epicKeys.contains(key)) continue;
    if (!seen.add(key)) continue;
    filtered.add(promo);
  }
  final uniqueEpic = <SourcePromo>[];
  final seenEpic = <String>{};
  for (final promo in epicGames) {
    if (seenEpic.add(promo.id)) uniqueEpic.add(promo);
  }
  return (gamerPower: filtered, epicGames: uniqueEpic);
}
