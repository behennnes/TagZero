/// Identitas rilis aplikasi.
///
/// [version] wajib sama dengan `version:` di `pubspec.yaml`. Keselarasan ini
/// diperiksa oleh `test/unit/services_test.dart` dan dipakai sebagai
/// `appVersion` pada berkas backup JSON.
abstract final class AppInfo {
  static const String name = 'TagZero';
  static const String packageId = 'com.tagzero.app';
  static const String version = '1.0.0+1';
  static const String nativeChannel = 'com.tagzero.app/native';
}

/// Endpoint resmi dan tautan atribusi.
///
/// GamerPower hanya memakai domain `.com` (base API dan atribusi).
/// CheapShark `/redirect?dealID=...` hanya dibuka di browser eksternal lewat
/// `url_launcher`, tidak pernah dipanggil sebagai endpoint HTTP.
abstract final class Endpoints {
  static const String gamerPowerApiBaseUrl =
      'https://www.gamerpower.com/api';
  static const String gamerPowerAttributionUrl =
      'https://www.gamerpower.com';

  static const String cheapSharkApiBaseUrl =
      'https://www.cheapshark.com/api/1.0';
  static const String cheapSharkAttributionUrl = 'https://www.cheapshark.com';

  /// Frankfurter v2 mengembalikan field datar `rate`
  /// (`{"date": "...", "base": "USD", "quote": "IDR", "rate": 18429}`).
  static const String frankfurterApiBaseUrl = 'https://api.frankfurter.dev';
  static const String frankfurterUsdIdrUrl =
      'https://api.frankfurter.dev/v2/rate/usd/idr';

  /// Tautan atribusi resmi Frankfurter (bukan `api.frankfurter.app`).
  static const String frankfurterAttributionUrl = 'https://frankfurter.dev';

  /// URL redirect CheapShark untuk dibuka manual di browser eksternal.
  static String cheapSharkRedirectUrl(String dealId) {
    final encoded = Uri.encodeQueryComponent(dealId.trim());
    return 'https://www.cheapshark.com/redirect?dealID=$encoded';
  }
}

/// Batas dan kunci penyimpanan lokal.
abstract final class StorageKeys {
  static const String prefix = 'tagzero.';
  static const String themeMode = '${prefix}theme_mode';
  static const String filterFree = '${prefix}filters.free';
  static const String filterSale = '${prefix}filters.sale';
  static const String presets = '${prefix}presets';
  static const String presetsSeeded = '${prefix}presets.seeded';
  static const String wishlist = '${prefix}wishlist';
  static const String cart = '${prefix}cart';
  static const String owned = '${prefix}owned';
  static const String linkedAccounts = '${prefix}linked_accounts';
}
