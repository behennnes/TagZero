import '../models/catalog_item.dart';

/// Katalog seed lokal untuk tahap Bagian 3.
///
/// Tidak ada request jaringan di sini. Semua tanggal dihitung relatif terhadap
/// [nowUtc] agar item tetap aktif, ada yang berakhir < 24 jam, dan pagination
/// 15/halaman selalu bisa diuji. `targetUrl` selalu URL resmi toko (tanpa
/// `dealID` CheapShark fiktif).
List<CatalogItem> buildSeedCatalog({DateTime? nowUtc}) {
  final now = (nowUtc ?? DateTime.now()).toUtc();
  return <CatalogItem>[
    ..._freeItems(now),
    ..._saleItems(now),
  ];
}

String _searchUrl(String store, String title) {
  final q = Uri.encodeQueryComponent(title);
  switch (store) {
    case 'Steam':
      return 'https://store.steampowered.com/search/?term=$q';
    case 'GOG':
      return 'https://www.gog.com/en/games?query=$q';
    case 'Epic Games Store':
      return 'https://store.epicgames.com/en-US/browse?q=$q';
    case 'Humble Store':
      return 'https://www.humblebundle.com/store/search?search=$q';
    case 'Fanatical':
      return 'https://www.fanatical.com/en/search?search=$q';
    case 'Green Man Gaming':
      return 'https://www.greenmangaming.com/search?query=$q';
    case 'itch.io':
      return 'https://itch.io/search?q=$q';
    case 'Prime Gaming':
      return 'https://gaming.amazon.com/home';
    case 'Google Play':
      return 'https://play.google.com/store/search?q=$q&c=apps';
    default:
      return 'https://www.gamerpower.com/';
  }
}

List<CatalogItem> _freeItems(DateTime now) {
  CatalogItem item({
    required String id,
    required String title,
    required String store,
    required List<String> platforms,
    String promoType = 'Full Game',
    required int normalPrice,
    required Duration addedAgo,
    Duration? endsIn,
    String? description,
  }) {
    return CatalogItem(
      id: id,
      title: title,
      store: store,
      platforms: platforms,
      promoType: promoType,
      category: PromoCategory.free,
      description:
          description ??
          'Klaim $title secara gratis di $store selama periode promo.',
      targetUrl: _searchUrl(store, title),
      normalPriceIdr: normalPrice,
      salePriceIdr: 0,
      startsAtUtc: now.subtract(addedAgo),
      endsAtUtc: endsIn == null ? null : now.add(endsIn),
      source: store == 'Prime Gaming' ? 'GamerPower' : 'GamerPower',
    );
  }

  return <CatalogItem>[
    item(
      id: 'free-01',
      title: 'Celestial Keep',
      store: 'Epic Games Store',
      platforms: const <String>['PC'],
      normalPrice: 189000,
      addedAgo: const Duration(days: 1),
      endsIn: const Duration(hours: 6),
      description:
          'Mystery game mingguan Epic: klaim sebelum jendela 24 jam berakhir.',
    ),
    item(
      id: 'free-02',
      title: 'Neon Drift Circuit',
      store: 'Epic Games Store',
      platforms: const <String>['PC'],
      normalPrice: 149000,
      addedAgo: const Duration(days: 2),
      endsIn: const Duration(days: 5),
    ),
    item(
      id: 'free-03',
      title: 'Harbor Builders',
      store: 'Epic Games Store',
      platforms: const <String>['PC'],
      normalPrice: 129000,
      addedAgo: const Duration(hours: 20),
      endsIn: const Duration(days: 3),
    ),
    item(
      id: 'free-04',
      title: 'Echoes of the Vault',
      store: 'GOG',
      platforms: const <String>['PC'],
      normalPrice: 169000,
      addedAgo: const Duration(days: 3),
      endsIn: const Duration(days: 6),
      description: 'Giveaway GOG terbatas, klaim ke koleksi sebelum habis.',
    ),
    item(
      id: 'free-05',
      title: 'Pixel Smith',
      store: 'itch.io',
      platforms: const <String>['PC'],
      normalPrice: 45000,
      addedAgo: const Duration(days: 4),
    ),
    item(
      id: 'free-06',
      title: 'Loot Runner',
      store: 'Prime Gaming',
      platforms: const <String>['PC'],
      promoType: 'Loot',
      normalPrice: 80000,
      addedAgo: const Duration(days: 5),
      endsIn: const Duration(days: 14),
      description: 'Paket loot dalam game untuk anggota Prime Gaming.',
    ),
    item(
      id: 'free-07',
      title: 'Starfall Tactics',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 219000,
      addedAgo: const Duration(hours: 14),
      endsIn: const Duration(hours: 18),
      description: 'Free-to-keep Steam, hanya tersisa kurang dari sehari.',
    ),
    item(
      id: 'free-08',
      title: 'Tiny Garden Days',
      store: 'Google Play',
      platforms: const <String>['Android'],
      normalPrice: 39000,
      addedAgo: const Duration(days: 6),
    ),
    item(
      id: 'free-09',
      title: 'Orbit Notes',
      store: 'Google Play',
      platforms: const <String>['Android'],
      normalPrice: 29000,
      addedAgo: const Duration(days: 7),
      endsIn: const Duration(days: 4),
    ),
    item(
      id: 'free-10',
      title: 'Pocket Dungeon Zero',
      store: 'itch.io',
      platforms: const <String>['Android'],
      normalPrice: 25000,
      addedAgo: const Duration(days: 8),
    ),
    item(
      id: 'free-11',
      title: 'Cloud Runner Demo',
      store: 'Steam',
      platforms: const <String>['PC'],
      promoType: 'Beta',
      normalPrice: 59000,
      addedAgo: const Duration(days: 9),
      endsIn: const Duration(days: 2),
      description: 'Akses beta gratis untuk uji coba publik terbatas.',
    ),
    item(
      id: 'free-12',
      title: 'Mecha Workshop',
      store: 'Epic Games Store',
      platforms: const <String>['PC'],
      normalPrice: 159000,
      addedAgo: const Duration(days: 10),
      endsIn: const Duration(days: 9),
    ),
    item(
      id: 'free-13',
      title: 'Fable Fleet DLC',
      store: 'Steam',
      platforms: const <String>['PC'],
      promoType: 'DLC',
      normalPrice: 49000,
      addedAgo: const Duration(days: 11),
      endsIn: const Duration(days: 7),
    ),
    item(
      id: 'free-14',
      title: 'Snowline Tactics',
      store: 'GOG',
      platforms: const <String>['PC'],
      normalPrice: 139000,
      addedAgo: const Duration(days: 12),
      endsIn: const Duration(days: 11),
    ),
    item(
      id: 'free-15',
      title: 'Void Courier',
      store: 'Prime Gaming',
      platforms: const <String>['PC'],
      normalPrice: 99000,
      addedAgo: const Duration(days: 13),
      endsIn: const Duration(days: 20),
    ),
    item(
      id: 'free-16',
      title: 'Sunset Skate',
      store: 'Google Play',
      platforms: const <String>['Android'],
      normalPrice: 35000,
      addedAgo: const Duration(days: 14),
      endsIn: const Duration(days: 13),
    ),
    item(
      id: 'free-17',
      title: 'Retro Cart Adventures',
      store: 'itch.io',
      platforms: const <String>['PC'],
      normalPrice: 32000,
      addedAgo: const Duration(days: 15),
    ),
    item(
      id: 'free-18',
      title: 'Castle Console Quest',
      store: 'Epic Games Store',
      platforms: const <String>['Console'],
      normalPrice: 249000,
      addedAgo: const Duration(days: 16),
      endsIn: const Duration(days: 8),
    ),
  ];
}

List<CatalogItem> _saleItems(DateTime now) {
  CatalogItem item({
    required String id,
    required String title,
    required String store,
    required List<String> platforms,
    String promoType = 'Full Game',
    required int normalPrice,
    required int salePrice,
    required int rating,
    required int reviews,
    required Duration addedAgo,
    Duration? endsIn,
    String? description,
  }) {
    return CatalogItem(
      id: id,
      title: title,
      store: store,
      platforms: platforms,
      promoType: promoType,
      category: PromoCategory.sale,
      description:
          description ??
          'Diskon $title di $store. Harga akhir dalam Rupiah, batas waktu WIB.',
      targetUrl: _searchUrl(store, title),
      normalPriceIdr: normalPrice,
      salePriceIdr: salePrice,
      startsAtUtc: now.subtract(addedAgo),
      endsAtUtc: endsIn == null ? null : now.add(endsIn),
      ratingPercent: rating,
      reviewCount: reviews,
      source: 'CheapShark',
    );
  }

  return <CatalogItem>[
    item(
      id: 'sale-01',
      title: 'Iron Meridian',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 420000,
      salePrice: 84000,
      rating: 92,
      reviews: 1240,
      addedAgo: const Duration(days: 1),
      endsIn: const Duration(days: 4),
    ),
    item(
      id: 'sale-02',
      title: 'Ashen Crown',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 350000,
      salePrice: 70000,
      rating: 88,
      reviews: 860,
      addedAgo: const Duration(days: 2),
      endsIn: const Duration(days: 2),
    ),
    item(
      id: 'sale-03',
      title: 'Deep Signal',
      store: 'GOG',
      platforms: const <String>['PC'],
      normalPrice: 260000,
      salePrice: 52000,
      rating: 90,
      reviews: 420,
      addedAgo: const Duration(days: 3),
      endsIn: const Duration(days: 5),
    ),
    item(
      id: 'sale-04',
      title: 'Frostline Colony',
      store: 'Epic Games Store',
      platforms: const <String>['PC'],
      normalPrice: 300000,
      salePrice: 45000,
      rating: 84,
      reviews: 310,
      addedAgo: const Duration(days: 4),
      endsIn: const Duration(days: 3),
    ),
    item(
      id: 'sale-05',
      title: 'Paper Kingdoms',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 160000,
      salePrice: 32000,
      rating: 95,
      reviews: 2100,
      addedAgo: const Duration(days: 5),
      endsIn: const Duration(days: 6),
    ),
    item(
      id: 'sale-06',
      title: 'Turbo Chase 2',
      store: 'Fanatical',
      platforms: const <String>['PC'],
      normalPrice: 240000,
      salePrice: 60000,
      rating: 81,
      reviews: 75,
      addedAgo: const Duration(days: 6),
      endsIn: const Duration(days: 8),
    ),
    item(
      id: 'sale-07',
      title: 'Buggy Racing',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 150000,
      salePrice: 15000,
      rating: 62,
      reviews: 500,
      addedAgo: const Duration(days: 7),
      endsIn: const Duration(days: 10),
    ),
    item(
      id: 'sale-08',
      title: 'Lantern Story',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 120000,
      salePrice: 36000,
      rating: 89,
      reviews: 32,
      addedAgo: const Duration(days: 8),
      endsIn: const Duration(days: 7),
    ),
    item(
      id: 'sale-09',
      title: 'Nebula Command',
      store: 'GOG',
      platforms: const <String>['PC'],
      normalPrice: 200000,
      salePrice: 50000,
      rating: 78,
      reviews: 600,
      addedAgo: const Duration(days: 9),
      endsIn: const Duration(days: 9),
    ),
    item(
      id: 'sale-10',
      title: 'Cozy Bakery',
      store: 'itch.io',
      platforms: const <String>['PC'],
      normalPrice: 80000,
      salePrice: 40000,
      rating: 94,
      reviews: 120,
      addedAgo: const Duration(days: 10),
    ),
    item(
      id: 'sale-11',
      title: 'Harbor Tycoon',
      store: 'Epic Games Store',
      platforms: const <String>['PC'],
      normalPrice: 180000,
      salePrice: 90000,
      rating: 82,
      reviews: 240,
      addedAgo: const Duration(days: 11),
      endsIn: const Duration(days: 12),
    ),
    item(
      id: 'sale-12',
      title: 'Dungeon Ledger',
      store: 'Humble Store',
      platforms: const <String>['PC'],
      normalPrice: 220000,
      salePrice: 66000,
      rating: 86,
      reviews: 180,
      addedAgo: const Duration(days: 12),
      endsIn: const Duration(days: 14),
    ),
    item(
      id: 'sale-13',
      title: 'Steam Tactics Pack',
      store: 'Fanatical',
      platforms: const <String>['PC'],
      promoType: 'DLC',
      normalPrice: 90000,
      salePrice: 45000,
      rating: 80,
      reviews: 100,
      addedAgo: const Duration(days: 13),
      endsIn: const Duration(days: 15),
    ),
    item(
      id: 'sale-14',
      title: 'Green Man Bundle',
      store: 'Green Man Gaming',
      platforms: const <String>['PC'],
      normalPrice: 280000,
      salePrice: 112000,
      rating: 79,
      reviews: 410,
      addedAgo: const Duration(days: 14),
      endsIn: const Duration(days: 16),
    ),
    item(
      id: 'sale-15',
      title: 'Mobile Blade',
      store: 'itch.io',
      platforms: const <String>['PC', 'Android'],
      normalPrice: 60000,
      salePrice: 24000,
      rating: 87,
      reviews: 65,
      addedAgo: const Duration(days: 15),
      endsIn: const Duration(days: 18),
    ),
    item(
      id: 'sale-16',
      title: 'Console Legends',
      store: 'Humble Store',
      platforms: const <String>['Console'],
      normalPrice: 320000,
      salePrice: 160000,
      rating: 85,
      reviews: 150,
      addedAgo: const Duration(days: 16),
      endsIn: const Duration(days: 20),
    ),
    item(
      id: 'sale-17',
      title: 'Old School Doom',
      store: 'GOG',
      platforms: const <String>['PC'],
      normalPrice: 100000,
      salePrice: 10000,
      rating: 68,
      reviews: 900,
      addedAgo: const Duration(days: 17),
      endsIn: const Duration(days: 22),
    ),
    item(
      id: 'sale-18',
      title: 'Last Light Bundle',
      store: 'Steam',
      platforms: const <String>['PC'],
      normalPrice: 130000,
      salePrice: 13000,
      rating: 91,
      reviews: 1400,
      addedAgo: const Duration(days: 18),
      endsIn: const Duration(days: 11),
    ),
  ];
}
