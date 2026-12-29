# TagZero

![Build TagZero APK](https://github.com/behennnes/TagZero/actions/workflows/build-apk.yml/badge.svg)

Aplikasi Android agregator promo game gratis dan diskon lintas platform yang dibangun dengan **Flutter**. Dirancang dengan antarmuka minimalis berfokus pada keterbacaan , penyimpanan lokal, dan backup portabel tanpa bergantung pada server backend pribadi.

> **Status pengembangan:** Tahap 1-4B (`1.0.0+1`) selesai dan build APK `arm64-v8a` berjalan di GitHub Actions. Katalog memakai API live GamerPower, CheapShark, Frankfurter, dan Epic Games Store dengan cache lokal serta fallback katalog cadangan saat offline. Akun Steam dan itch.io mendukung sinkronisasi manual dengan API key milik pengguna sendiri.

## Prinsip Desain

- **Dua tema kontras terukur:** Technical Dark (`#0F1115`, default) dan Editorial Print (`#F5F3EE`).
- **Struktur bersih:** Rasio thumbnail `16:9`, border tipis (*hairline* `1px`), angka *tabular*, tanpa gradasi, shadow berat, maupun emoji UI.
- **Lokal terlebih dahulu:** Worker dijalankan secara lokal di Flutter, notifikasi bersifat *in-app*, dan data pengguna tersimpan langsung di perangkat.

## Fitur Saat Ini (Bagian 1-4B)

| Bagian | Cakupan Fitur |
| --- | --- |
| **Katalog** | Data live GamerPower, CheapShark, Epic Games Store, dan kurs USD/IDR Frankfurter; cache offline, pull-to-refresh, cover art 16:9, switch `Gratis \| Diskon`, pencarian judul/toko + mode `Persis`, filter platform (`PC`, `Android`, `iOS`, `Console`), filter lengkap, preset filter tersimpan, pengurutan, keranjang lokal, salin tautan, menu bagikan, dan label `Dimiliki` dari koleksi manual atau library tersinkron |
| **Akun** | Ringkasan `Wishlist`, `Keranjang`, dan `Koleksi`; metadata akun dengan pengidentifikasi dan catatan; BYO API key Steam/itch.io, sinkronisasi manual library, statistik game/jam main, avatar HTTPS dengan fallback monogram, status jujur (`Lokal · Manual`, `Tersinkron`, `Profil Privat`, `Gagal sync`), cache offline non-rahasia, serta pemindaian game Android terpasang yang opt-in |
| **Pengaturan** | Pengalih tema gelap/terang, atribusi sumber data, serta ekspor/impor **Backup JSON** (`schema v1`, maks. `2 MB`, mode `Merge` atau `Replace`) via `FileProvider` |

Kunci API, token autentikasi, password, cache library hasil sinkronisasi, dan daftar package terpasang **tidak pernah** dimasukkan ke file backup JSON. API key hanya disimpan di `flutter_secure_storage` (RSA OAEP + AES-GCM, tanpa opsi deprecated `encryptedSharedPreferences`), terpisah dari backup. `allowBackup="false"` dan aturan ekstraksi data menjaga penyimpanan aman tidak ikut cloud backup.

### Sinkronisasi BYO Key

- **Steam Web API**: mendukung SteamID64, URL `/profiles/...`, URL `/id/...`, atau vanity slug. Wajib profil publik dan detail game publik; bila `communityvisibilitystate != 3` atau daftar game tertutup, kartu berstatus `Profil Privat`. API key dibuat di `steamcommunity.com/dev/apikey`.
- **itch.io API**: memakai header `Authorization: Bearer`, membaca profil dan `owned-keys` dengan paginasi aman (maks. 20 halaman, deduplikasi `game.id`). API key dibuat di pengaturan akun itch.io bagian API keys.
- Sinkronisasi hanya berjalan saat pengguna menekan `Sinkronkan`; tidak ada request otomatis saat aplikasi dibuka.

### Izin `QUERY_ALL_PACKAGES`

Fitur `Pindai Game di Perangkat` memakai `android.permission.QUERY_ALL_PACKAGES` untuk membaca aplikasi berkategori game secara lokal. Izin ini **khusus distribusi APK langsung/sideload** dan tidak boleh dianggap aman untuk publikasi Google Play. Bila kelak dirilis ke Google Play, ganti dengan deklarasi `<queries>` yang sempit atau ikuti formulir/kebijakan Play yang berlaku. Pemindaian tidak berjalan otomatis, hasilnya tidak disimpan permanen, dan tidak pernah dikirim ke server.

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
│   └── ui/                  # Halaman Katalog, Akun, Pengaturan, sheet, dan widget
├── test/                    # Unit test dan widget test
├── tool/                    # Skrip bantu aset branding dan splash screen
└── pubspec.yaml
