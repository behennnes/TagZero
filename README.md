# TagZero

![Build TagZero APK](https://github.com/behennnes/TagZero/actions/workflows/build-apk.yml/badge.svg)

Aplikasi Android agregator promo game gratis dan diskon lintas platform yang dibangun dengan **Flutter**. Dirancang dengan antarmuka minimalis berfokus pada keterbacaan , penyimpanan lokal, dan backup portabel tanpa bergantung pada server backend pribadi.

> **Status pengembangan:** Tahap 1-4A (`1.0.0+1`) selesai dan build APK `arm64-v8a` berjalan di GitHub Actions. Katalog memakai API live GamerPower, CheapShark, Frankfurter, dan Epic Games Store dengan cache lokal serta fallback katalog cadangan saat offline.

## Prinsip Desain

- **Dua tema kontras terukur:** Technical Dark (`#0F1115`, default) dan Editorial Print (`#F5F3EE`).
- **Struktur bersih:** Rasio thumbnail `16:9`, border tipis (*hairline* `1px`), angka *tabular*, tanpa gradasi, shadow berat, maupun emoji UI.
- **Lokal terlebih dahulu:** Worker dijalankan secara lokal di Flutter, notifikasi bersifat *in-app*, dan data pengguna tersimpan langsung di perangkat.

## Fitur Saat Ini (Bagian 1-4A)

| Bagian | Cakupan Fitur |
| --- | --- |
| **Katalog** | Data live GamerPower, CheapShark, Epic Games Store, dan kurs USD/IDR Frankfurter; cache offline, pull-to-refresh, cover art 16:9, switch `Gratis \| Diskon`, pencarian judul/toko + mode `Persis`, filter platform (`PC`, `Android`, `iOS`, `Console`), filter lengkap, preset filter tersimpan, pengurutan, keranjang lokal, salin tautan, dan menu bagikan |
| **Akun** | Ringkasan jumlah `Wishlist`, `Keranjang`, dan `Koleksi`, serta pencatatan metadata akun tertaut (provider, label, waktu tertaut) secara manual |
| **Pengaturan** | Pengalih tema gelap/terang, atribusi sumber data, serta ekspor/impor **Backup JSON** (`schema v1`, maks. `2 MB`, mode `Merge` atau `Replace`) via `FileProvider` |

Kunci API, token autentikasi, dan password **tidak pernah** dimasukkan ke file backup JSON.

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
│   ├── services/            # Client API live, cache katalog, backup JSON, parser, launcher, bridge native
│   ├── state/               # Controller dan scope state aplikasi
│   └── ui/                  # Halaman Katalog, Akun, Pengaturan, sheet, dan widget
├── test/                    # Unit test dan widget test
├── tool/                    # Skrip bantu aset branding dan splash screen
└── pubspec.yaml
