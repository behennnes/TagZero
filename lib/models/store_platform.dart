/// Platform toko yang dapat dipilih sebagai filter di katalog dan bookmark.
///
/// Toko lain tetap tampil saat filter "Semua" aktif dengan nama aslinya.
enum BookmarkPlatform {
  steam('Steam'),
  epicGames('Epic Games'),
  gog('GOG'),
  itchIo('itch.io'),
  googlePlay('Google Play');

  const BookmarkPlatform(this.label);

  final String label;

  static BookmarkPlatform? fromStore(String store) {
    final normalized = store.trim().toLowerCase();
    return switch (normalized) {
      'steam' => BookmarkPlatform.steam,
      'epic games' || 'epic games store' => BookmarkPlatform.epicGames,
      'gog' || 'gog.com' => BookmarkPlatform.gog,
      'itch.io' || 'itch' => BookmarkPlatform.itchIo,
      'google play' || 'google play store' => BookmarkPlatform.googlePlay,
      _ => null,
    };
  }

  static BookmarkPlatform? tryParse(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim().toLowerCase();
    for (final platform in values) {
      if (platform.name.toLowerCase() == value ||
          platform.label.toLowerCase() == value) {
        return platform;
      }
    }
    return null;
  }
}
