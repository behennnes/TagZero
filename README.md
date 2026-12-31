# TagZero

![Build TagZero APK](https://github.com/behennnes/TagZero/actions/workflows/build-apk.yml/badge.svg)

Aplikasi Android agregator promo game gratis dan diskon lintas platform yang dibangun dengan **Flutter**. Dirancang dengan antarmuka minimalis berfokus pada keterbacaan, penyimpanan lokal, dan backup portabel tanpa bergantung pada server backend pribadi.

> **Status pengembangan:** Tahap 1-4B (`1.0.0+1`) selesai dan build APK `arm64-v8a` berjalan di GitHub Actions. Katalog memakai API live GamerPower, CheapShark, Frankfurter, dan Epic Games Store dengan cache lokal serta fallback katalog cadangan saat offline. Akun Steam dan itch.io mendukung sinkronisasi manual dengan API key milik pengguna sendiri.

## Prinsip Desain

- **Dua tema kontras terukur:** Technical Dark (`#0F1115`, default) dan Editorial Print (`#F5F3EE`).
- **Struktur bersih:** Rasio thumbnail `16:9`, border tipis (*hairline* `1px`), angka *tabular*, tanpa gradasi, shadow berat, maupun emoji UI.
- **Lokal terlebih dahulu:** Worker dijalankan secara lokal di Flutter, notifikasi bersifat *in-app*, dan data pengguna tersimpan langsung di perangkat.

## Fitur Saat Ini (Bagian 1-4B)

| Bagian | Cakupan Fitur |
| --- | --- |
| **Katalog** | Data live GamerPower, CheapShark, Epic Games Store, dan kurs USD/IDR Frankfurter; cache offline, pull-to-refresh, cover art 16:9, chip tipe `Semua \| Gratis \| Diskon` yang dapat dikombinasikan, chip platform toko (`Semua`, `Steam`, `Epic Games`, `GOG`, `itch.io`, `Google Play`), pencarian judul/toko + mode `Persis`, pencarian harga normal CheapShark (`onSale=0`) saat mencari di mode `Semua`, filter lengkap, preset filter tersimpan, pengurutan, keranjang lokal, salin tautan, menu bagikan, serta aksi `Tandai Dimiliki` yang sinkron dengan koleksi manual dan library tersinkron |
| **Akun** | Ringkasan `Wishlist`, `Keranjang`, dan `Koleksi`; metadata akun dengan pengidentifikasi dan catatan; BYO API key Steam/itch.io, sinkronisasi manual library, statistik game/jam main, avatar HTTPS dengan fallback monogram, status jujur (`Lokal · Manual`, `Tersinkron`, `Profil Privat`, `Gagal sync`), dan cache offline non-rahasia |
| **Bookmark** | Segmented `Bookmark \| Dimiliki`; mode `Dimiliki` menggabungkan library Steam/itch.io tersinkron dan koleksi manual dengan deduplikasi per platform, filter platform, badge platform saat filter `Semua`, serta hapus/Urungkan khusus entri manual |
| **Pengaturan** | Pengalih tema gelap/terang, atribusi sumber data, serta ekspor/impor **Backup JSON** (`schema v1`, maks. `2 MB`, mode `Merge` atau `Replace`) via `FileProvider`; backup lama tetap dapat diimpor dan diekspor kompatibel |

Kunci API, token autentikasi, password, dan cache library hasil sinkronisasi **tidak pernah** dimasukkan ke file backup JSON. API key hanya disimpan di `flutter_secure_storage` (RSA OAEP + AES-GCM, tanpa opsi deprecated `encryptedSharedPreferences`), terpisah dari backup. `allowBackup="false"` dan aturan ekstraksi data menjaga penyimpanan aman tidak ikut cloud backup.

### Sinkronisasi BYO Key

- **Steam Web API**: mendukung SteamID64, URL `/profiles/...`, URL `/id/...`, atau vanity slug. Wajib profil publik dan detail game publik; bila `communityvisibilitystate != 3` atau daftar game tertutup, kartu berstatus `Profil Privat`. API key dibuat di `steamcommunity.com/dev/apikey`.
- **itch.io API**: memakai header `Authorization: Bearer`, membaca profil dan `owned-keys` dengan paginasi aman (maks. 20 halaman, deduplikasi `game.id`). API key dibuat di pengaturan akun itch.io bagian API keys.
- Sinkronisasi hanya berjalan saat pengguna menekan `Sinkronkan`; tidak ada request otomatis saat aplikasi dibuka.

### Izin & Privasi

Aplikasi tidak memindai aplikasi terpasang dan tidak meminta izin `QUERY_ALL_PACKAGES`. Manifest hanya memuat izin internet dan deklarasi `<queries>` sempit untuk membuka tautan promo, Steam, dan mesin teks Flutter.

## Struktur Proyek

```text
.
├── .github/workflows/
│   └── build-apk.yml        # Workflow build release APK arm64-v8a
├── android/                 # Konfigurasi native Android, MainActivity.kt, dan FileProvider
├── lib/
│   ├── core/                # Palet warna, tema, dan formatter
│   ├── data/                # Katalog cadangan lokal
│   ├── models/              # Model katalog, sumber promo, filter, preset, dan data pengguna
│   ├── services/            # Client API live (promo, Steam, itch.io), cache, backup JSON, keamanan, ownership, bridge native
│   ├── state/               # Controller dan scope state aplikasi
│   └── ui/                  # Halaman Promo, Bookmark, Akun, Pengaturan, sheet, dan widget
├── test/                    # Unit test dan widget test
├── tool/                    # Skrip bantu aset branding dan splash screen
└── pubspec.yaml
