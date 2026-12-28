# TagZero

Agregator promo game lintas toko untuk Android. Nama aplikasi **TagZero**, application ID dan namespace **`com.tagzero.app`**, ikon serta splash diturunkan dari logo resmi `branding/tagzero-logo-source.jpg` (salinan `Pictures/TagZero.jpg`).

Dokumen ini mencakup **Bagian 1 (identitas, ikon adaptif/monokrom, splash gelap)**, **Bagian 2 (signing permanen, workflow, versioning, audit manifest)**, dan **Bagian 3 (tiga tab, katalog seed lokal, preset & filter, backup/restore JSON, salin/bagikan promo, empty state, atribusi)**. Modul live API, kurasi otomatis, dan sinkronisasi akun masih ditunda dan dicatat di bagian Status Tahap.

---

## 1. Identitas, Logo, Ikon & Splash

### Sumber dan turunan aset

| File | Ukuran | Kegunaan |
|---|---|---|
| `branding/tagzero-logo-source.jpg` | 2048×2048 | Sumber asli, tidak masuk APK |
| `assets/branding/tagzero_logo.png` | 1024×1024 | Logo utuh untuk layar aplikasi |
| `assets/branding/tagzero_mark.png` | 1024×1024 | Tiket transparan untuk AppBar/tile merek |
| `assets/icon/tagzero_icon.png` | 1024×1024 | Ikon legacy, latar krem `#F3F0E7` |
| `assets/icon/tagzero_foreground.png` | 1024×1024 | Foreground adaptive, tiket dalam safe zone 66% (676 px) |
| `assets/icon/tagzero_monochrome.png` | 1024×1024 | Siluet untuk themed icon Android 13+ |
| `assets/icon/tagzero_splash_android12.png` | 1152×1152 | Splash Android 12+, krem di dalam lingkaran 768 px, tanpa `icon_background_color` |
| `assets/icon/tagzero_splash.png` | 768×768 | Splash Android < 12 (tampil 192 dp pada density 4×) |

Konfigurasi:

- `flutter_launcher_icons.yaml`: `android: true`, `image_path`, `adaptive_icon_background: "#F3F0E7"`, `adaptive_icon_foreground`, `adaptive_icon_foreground_inset: 16`, `adaptive_icon_monochrome`.
- `pubspec.yaml` blok `flutter_native_splash`: `color`/`color_dark` dan `android_12.color`/`color_dark` bernilai `#0F1115`, dengan `image` untuk Android 12+ dan pre-12.
- Resource hasil generator sudah tersimpan di repo, termasuk `mipmap-anydpi-v26/ic_launcher.xml` (background, foreground + inset 16%, monochrome), `drawable-*/ic_launcher_foreground.png`, `drawable-*/ic_launcher_monochrome.png`, `drawable-*/splash.png`, `drawable-*/android12splash.png`.
- Fallback tema native: `drawable/launch_background.xml` dan `drawable-v21/launch_background.xml` (serta varian `drawable-night*`) memakai `@color/splash_background` = `#0F1115`; `values/styles.xml`, `values-night/styles.xml`, `values-v31/styles.xml`, dan `values-night-v31/styles.xml` memakai `NormalTheme` dengan `windowBackground = @color/splash_background` (`#0F1115`) sehingga tidak ada kilatan putih saat Flutter belum menggambar frame pertama.

### Menjalankan ulang generator

Aset PNG di atas **sudah ada di repo**, jadi GitHub Actions tidak perlu menjalankan generator. Jalankan langkah ini hanya jika logo diganti:

```bash
# butuh Python 3 + Pillow hanya di mesin lokal, bukan di CI
python3 tool/generate_branding_assets.py
flutter pub get
dart run flutter_launcher_icons
dart run flutter_native_splash:create
python3 tool/patch_splash_styles.py
flutter test
```

`tool/patch_splash_styles.py` wajib dijalankan setelah `flutter_native_splash:create` karena generator menulis ulang `styles.xml` dan mengembalikan `NormalTheme` ke `?android:colorBackground` (putih pada mode terang). Skrip ini idempoten dan juga memeriksa bahwa resource splash hasil generator benar-benar ada sebelum memodifikasi XML.

Jika file PNG sumber belum tersedia, jangan jalankan generator: `tool/patch_splash_styles.py` akan berhenti dengan daftar resource yang hilang, dan konfigurasi di `flutter_launcher_icons.yaml`/`pubspec.yaml` hanya merujuk file yang memang ada di repo.

### Jika `flutter pub get` bentrok pada paket `args`

Kedua generator sudah memakai `args 2.7.0` yang kompatibel. Bila suatu saat muncul konflik solver antara `flutter_launcher_icons` dan `flutter_native_splash`, pilih salah satu:

1. Tambahkan override di `pubspec.yaml`:

   ```yaml
   dependency_overrides:
     args: ^2.7.0
   ```

2. Atau jalankan generator satu per satu: komentari sementara salah satu `dev_dependencies`, jalankan `flutter pub get` + generator pertama, lalu aktifkan kembali dan jalankan generator kedua.

Keduanya hanya `dev_dependencies`, tidak ikut masuk APK rilis.

---

## 2. Signing Permanen, Workflow & Versioning

### Perilaku signing

`android/app/build.gradle.kts` membaca kredensial dari environment lebih dulu, lalu dari `android/key.properties`:

| Environment (GitHub Actions) | `key.properties` | Isi |
|---|---|---|
| `KEYSTORE_PATH` | `storeFile` | path `.jks`, relatif terhadap `android/` atau absolut |
| `KEYSTORE_PASSWORD` | `storePassword` | password keystore |
| `KEY_ALIAS` | `keyAlias` | alias kunci, mis. `tagzero` |
| `KEY_PASSWORD` | `keyPassword` | password kunci |

- Jika keempat nilai lengkap dan file keystore ada → release memakai `signingConfigs.release`.
- Jika belum lengkap → build tetap jalan memakai debug keystore dan log menampilkan `PERINGATAN SIGNING: ...` agar build uji pertama tidak gagal.
- Keystore dan `android/key.properties` sudah masuk `.gitignore` (`*.jks`, `*.keystore`, `*.b64`, `key.properties`).

Contoh `android/key.properties` untuk build lokal: salin `android/key.properties.example`.

> **Penting:** APK debug-signed dan APK upload-key permanen tidak bisa saling menimpa. Jika pernah memasang APK hasil build sebelum secrets diisi, uninstall dulu sekali, baru pasang APK bertanda kunci permanen.

### 3 langkah membuat keystore, base64, dan GitHub Secrets (Termux)

```bash
# 1. Buat keystore permanen (simpan file ini + password di tempat aman)
pkg install openjdk-17
mkdir -p ~/keys/tagzero && cd ~/keys/tagzero
keytool -genkeypair -v -keystore upload-keystore.jks \
  -alias tagzero -keyalg RSA -keysize 2048 -validity 10000

# 2. Ubah ke base64 satu baris
base64 upload-keystore.jks | tr -d '\n' > keystore.b64
# Termux: salin ke clipboard (butuh paket termux-api)
termux-clipboard-set < keystore.b64

# 3. Isi GitHub Secrets
# Buka repo GitHub -> Settings -> Secrets and variables -> Actions -> New repository secret
#   KEYSTORE_BASE64    = seluruh isi keystore.b64
#   KEYSTORE_PASSWORD  = password keystore saat keytool
#   KEY_ALIAS          = tagzero
#   KEY_PASSWORD       = password kunci (biasanya sama dengan KEYSTORE_PASSWORD)
```

Jangan pernah meng-commit `upload-keystore.jks`, `keystore.b64`, atau `key.properties`. Simpan cadangan keystore dan password di luar repo: kehilangan keystore permanen berarti APK tidak bisa memperbarui instalasi lama.

### Workflow GitHub Actions

`.github/workflows/build-apk.yml` berjalan pada push ke `main`/`master` dan `workflow_dispatch`:

1. Checkout, Java 17 (Temurin), Flutter stable.
2. Membaca `version` dari `pubspec.yaml`, memvalidasi format `X.Y.Z+N`, lalu menyiapkan `APP_VERSION_NAME`, `APP_BUILD_NUMBER`, `APK_FILE_NAME`.
3. Men-decode `KEYSTORE_BASE64` ke `android/app/upload-keystore.jks` hanya jika secret tersedia; meneruskan `KEYSTORE_PATH`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` ke langkah build.
4. `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`.
5. `flutter build apk --release --target-platform android-arm64`.
6. Menyalin APK menjadi `TagZero-v<versi>-build<build>-arm64-v8a.apk` dan mengunggah artifact `TagZero-v<versi>-build<build>-arm64-v8a-apk`.

Download hasil: tab **Actions** → pilih workflow run terbaru → bagian **Artifacts** → unduh `TagZero-vX.Y.Z-buildN-arm64-v8a-apk` (berisi zip dengan APK di dalamnya).

### Versioning

`pubspec.yaml`: `version: 1.0.0+1` (`X.Y.Z+N`).

- Naikkan `+N` untuk **setiap** APK yang dibagikan/di-build ulang agar version code Android selalu bertambah: `1.0.0+1` → `1.0.0+2`.
- Naikkan `X.Y.Z` saat ada perubahan fitur/perbaikan yang berarti: `1.0.0+2` → `1.0.1+3` → `1.1.0+4`.
- Jangan pernah menurunkan atau memakai ulang `+N`; Android menolak update dengan version code lebih kecil.
- Nama artifact dan file APK mengikuti nilai ini secara otomatis.

### Audit `AndroidManifest.xml` utama

- `<uses-permission android:name="android.permission.INTERNET" />` ada di `android/app/src/main/AndroidManifest.xml` (bukan hanya `src/debug`/`src/profile`).
- `<queries>` Android 11+ memuat `VIEW` + `BROWSABLE` untuk skema `https` dan `http`, serta `VIEW` untuk `steam` dan `market`.
- `android:label="TagZero"`, `android:icon`/`roundIcon="@mipmap/ic_launcher"`.
- `allowBackup="false"`, `fullBackupContent="false"`, `dataExtractionRules` mengecualikan seluruh data; `usesCleartextTraffic="false"`.
- `QUERY_ALL_PACKAGES` sengaja tidak diaktifkan; komentar di manifest menjelaskan cara mengaktifkannya khusus APK pribadi bila fitur pindai aplikasi terpasang ditambahkan.

---

## 3. Fitur Bagian 3 (Katalog Lokal, Filter, Backup & Berbagi)

### Tiga tab dan segmented Gratis | Diskon

- Bottom navigation datar: **Katalog**, **Akun**, **Pengaturan** (`IndexedStack`, state tiap tab dipertahankan).
- Tab **Katalog** memiliki segmented switch `Gratis | Diskon`. Masing-masing kategori menyimpan filter, urutan, dan halaman sendiri di `shared_preferences` dengan prefix `tagzero.`.
- Katalog tahap ini memakai **seed lokal** `lib/data/seed_catalog.dart`: 18 promo gratis + 18 diskon, tanggal relatif terhadap waktu sekarang, tanpa request jaringan. Tautan tujuan berupa URL resmi toko/pencarian (tidak ada `dealID` CheapShark fiktif).
- Urutan area atas Katalog: baris preset (satu baris, scroll horizontal) → `Simpan Filter` (hanya muncul bila filter aktif) → pencarian dengan ikon toggle `Persis` di dalam search bar → chip platform + tombol `Filter` berbadge → chip filter aktif + `Reset Semua` → kontrol urutan → daftar kartu promo → pagination **15 per halaman**. Jarak vertikal antarbaris dijaga 6–8dp.
- **Preset**: dua preset bawaan (`PC Gratis Resmi`, `Diskon ≥ 75% Rating Bagus`) di-seed sekali saat pertama dibuka. Tap preset menerapkan kategori, filter, urutan, dan kembali ke halaman 0 di tab Katalog. Preset aktif ditandai border/surface; tidak ada tombol hapus inline. Preset dihapus lewat tekan lama + dialog konfirmasi; flag `tagzero.presets.seeded` mencegah preset bawaan muncul kembali setelah dihapus.
- **Simpan Filter** menyimpan filter, kategori, dan urutan tab aktif sebagai preset pengguna.
- **Persis** (ikon kecil di search bar) mencocokkan seluruh kata utuh; tanpa Persis pencarian bersifat substring pada judul, toko, platform, dan jenis promo.
- **Reset Semua** menghapus filter, platform, pencarian, mengembalikan urutan default (`Terbaru` untuk Gratis, `Diskon tertinggi` untuk Diskon), dan kembali ke halaman 0.
- 12 mode urutan: Terbaru, Diskon tertinggi, Harga terendah, Harga tertinggi, Segera berakhir, Rating tertinggi, Ulasan terbanyak, Hemat terbesar, Nilai terbaik, Judul A–Z, Judul Z–A, Toko A–Z.
- Bottom sheet **Filter** berisi diskon minimal dan harga maksimal (khusus Diskon), rating minimal, ulasan minimal, jenis promo, dan toko. Tombol `Reset` di sheet hanya menghapus field sheet; `Terapkan (N)` menerapkan draft.
- Kartu promo memakai thumbnail 16:9 flat buatan lokal (monogram), badge sudut atas ber-backdrop gelap tipis: `GRATIS`/`-N%` dengan `accentFree`, `SEGERA` untuk sisa waktu < 24 jam dengan `accentUrgent`, dan jenis promo. Toko serta platform tampil sebagai baris metadata di bawah judul, bukan di atas thumbnail. Rating kosong tidak menampilkan baris “Tanpa rating”; hitung mundur ringkas (`Sisa 17j 59m`) dirender monospace tabular. Aksi kartu: `Klaim`, wishlist, keranjang, salin, dan bagikan. Detail promo tampil di bottom sheet.

### Salin & bagikan promo

Format teks (`lib/core/formatters.dart`, `PromoText.build`):

```text
Judul — Toko/Platform
Gratis Rp0 (normal RpX)
Batas: s.d. <tanggal jam> WIB
Link: URL
```

Untuk promo diskon, baris harga menjadi `Diskon -Y% jadi RpZ (normal RpX)`. Bila batas waktu tidak ada, barisnya `Batas: tidak dicantumkan`. Tanggal/jam selalu dalam WIB (UTC+7).

- **Salin** memakai `Clipboard.setData` lalu menampilkan SnackBar konfirmasi.
- **Bagikan** memanggil MethodChannel native `com.tagzero.app/native` (`lib/services/native_bridge.dart` → `MainActivity.kt`). `shareText` mengirim `Intent.ACTION_SEND` bertipe `text/plain`.
- `Klaim` dan tautan atribusi selalu dibuka di browser/aplikasi eksternal lewat `url_launcher` (`LaunchMode.externalApplication`), hanya untuk skema `http`/`https`.

### Backup & restore JSON (schema v1)

- Ekspor membuat JSON schema v1 (`schemaVersion`, `exportedAtUtc`, `appVersion`, `wishlist`, `cart`, `owned`, `linkedAccounts`, `filterState`, `savedPresets`) melalui `BackupCodec.encode`. `appVersion` diambil dari `AppInfo.version` (`lib/core/constants.dart`) yang **wajib sama** dengan `version:` di `pubspec.yaml`; keselarasan diperiksa unit test. Jika versi dinaikkan, ubah keduanya.
- `shareBackup` native memvalidasi isi ≤ 2 MB, menyanitasi nama berkas (`[A-Za-z0-9._-]`, selalu `.json`, tanpa path), menulis ke `cacheDir/exports/`, memangkas berkas lama hingga **5 ekspor terbaru**, lalu membagikan lewat `FileProvider` (`${applicationId}.fileprovider`, `res/xml/file_paths.xml`, `FLAG_GRANT_READ_URI_PERMISSION`).
- Impor memakai `file_picker` dengan **`FileType.any`** (bukan filter `custom`/`json` yang tidak konsisten di sebagian file manager), lalu memvalidasi ekstensi `.json`, ukuran maksimal **2 MB**, UTF-8 valid, JSON objek, `schemaVersion == 1`, field wajib, dan isi tiap entri di `lib/services/backup_codec.dart`.
- Sebelum mutasi, Pengaturan menampilkan dialog ringkasan isi backup dengan pilihan **Gabungkan (Merge)**, **Timpa Semua (Replace)**, atau **Batal**.
- Aturan **Merge** deterministik:
  - `wishlist`/`cart`/`owned`: union berdasarkan `itemId`; bila duplikat, entri dengan `updatedAtUtc` terbaru dipakai; bila sama, entri lokal dipertahankan.
  - `linkedAccounts`: union berdasarkan `id`; duplikat selalu memakai metadata lokal.
  - `savedPresets`: union berdasarkan `id`; duplikat selalu memakai preset lokal.
  - `filterState` dan urutan: state lokal dipertahankan.
- **Replace** mengganti seluruh daftar, akun, preset, filter, dan urutan dengan isi backup.
- **Kebijakan tanpa rahasia**: model backup dan akun tertaut tidak memiliki field token, API key, password, cookie, atau authorization. Field tambahan semacam itu di berkas impor diabaikan dan tidak pernah ditulis ulang saat ekspor.
- `LinkedAccount` hanya menyimpan metadata non-rahasia (`provider`, `label`, waktu tertaut) yang ditambahkan manual di tab Akun; belum ada sinkronisasi otomatis.

### Empty state & kesiapan adaptor live

- Panel empty state datar (border 1 px) tersedia untuk: offline (dengan info `Cache terakhir: ...` bila ada), timeout, HTTP 429 (menampilkan estimasi `Retry-After` dari detik integer atau HTTP-date RFC 1123), dan filter/pencarian tanpa hasil (tombol `Reset Filter`).
- `Retry-After` diurai `RetryAfterParser`; `CatalogFailure` di `AppController` saat ini disuntikkan lewat state/`setFailure` dan `Coba Lagi` memulihkan katalog seed. Pada tahap seed lokal tidak ada request jaringan, sehingga panel ini tidak muncul otomatis; adaptor live berikutnya tinggal mengisi `CatalogFailure` yang sama.

### Endpoint, parser, dan atribusi

- **GamerPower**: basis API `https://www.gamerpower.com/api` dan atribusi `https://www.gamerpower.com` (hanya domain `.com`, tidak pernah `.net`). Unit test memindai seluruh `lib/` untuk memastikan tidak ada `gamerpower.net`.
- **CheapShark**: basis API `https://www.cheapshark.com/api/1.0`; tautan `/redirect?dealID=...` hanya dibentuk sebagai URL browser eksternal (`Endpoints.cheapSharkRedirectUrl`) dan tidak pernah dipanggil sebagai API. `CheapSharkQuery` selalu mengirim `lowerPrice`/`upperPrice` sebagai bilangan bulat: `lowerPrice = ceil(minUsd) - 1`, tidak dikirim bila min ≤ 0 (tidak pernah negatif), maksimum 49; `upperPrice` minimum 1 dan nilai ≥ 50 dipetakan ke 50 (tanpa batas).
- **Frankfurter**: `https://api.frankfurter.dev/v2/rate/usd/idr` dengan field datar `rate`, fallback `rates["IDR"]` untuk respons v1; tautan atribusi `https://frankfurter.dev`. `FrankfurterRateParser` mengabaikan nilai non-positif/tidak valid.
- Atribusi di Pengaturan membuka GamerPower, CheapShark, dan Frankfurter di browser eksternal. ITAD belum ditampilkan sebagai sumber aktif.

### Dependensi & verifikasi

Dependensi runtime baru: `shared_preferences ^2.5.6`, `file_picker ^13.6.3`, `url_launcher ^6.3.3`. `flutter pub get` tidak melaporkan konflik `args`, sehingga **tidak ada** `dependency_overrides` yang ditambahkan. Plugin Android `androidx.core:core-ktx:1.16.0` dipakai untuk `FileProvider`; proyek memakai `compileSdk` 36 dan AGP 9.3.1 (memenuhi syarat minimum compileSdk ≥ 35 dan AGP ≥ 8.6.0).

Pemeriksaan lokal (tanpa `flutter build`/Gradle — APK dibangun CI):

```bash
flutter pub get
flutter analyze
flutter test
/opt/android-sdk/build-tools/36.0.0/aapt2 compile \
  --dir android/app/src/main/res -o /tmp/tagzero-res.zip
```

Unit test mencakup formatter Rupiah/WIB/PromoText, filter dan 12 mode urutan, invariant seed dan preset bawaan, validasi serta Merge/Replace backup (termasuk kebijakan tanpa rahasia dan `AppInfo.version` vs `pubspec.yaml`), parser `Retry-After`, Frankfurter, dan `CheapSharkQuery`, konsistensi endpoint GamerPower `.com`, serta pemeriksaan statis native/Manifest/Gradle. Widget test mencakup tiga tab, segmented, preset, pagination, filter sheet, empty state, kegagalan katalog, aksi promo, backup ekspor/impor, akun, tema, dan atribusi.

### Ditunda ke tahap berikutnya

- Klien API live (GamerPower, CheapShark, Frankfurter), cache jaringan, dan kurasi otomatis.
- `flutter_secure_storage` dan penyimpanan token.
- Sinkronisasi akun Steam/Epic/GOG/itch.io/Google Play, `PackageManager` untuk pindai aplikasi terpasang, serta custom deep-link scheme.
- Bila ingin bump versi rilis Bagian 3, naikkan `version:` di `pubspec.yaml` **dan** `AppInfo.version` di `lib/core/constants.dart` bersamaan.

---

## 4. Struktur File Penting

- `pubspec.yaml` — identitas, versi, dependensi, font, aset, konfigurasi splash.
- `flutter_launcher_icons.yaml` — konfigurasi ikon adaptif/monokrom.
- `assets/fonts/` — Plus Jakarta Sans & JetBrains Mono beserta lisensi OFL.
- `assets/branding/`, `assets/icon/`, `branding/` — logo dan turunannya.
- `tool/generate_branding_assets.py`, `tool/patch_splash_styles.py` — skrip aset dan patch tema gelap.
- `android/app/build.gradle.kts` — namespace/applicationId `com.tagzero.app`, signing permanen + fallback debug, `androidx.core:core-ktx:1.16.0`.
- `android/app/src/main/kotlin/com/tagzero/app/MainActivity.kt` — channel `com.tagzero.app/native` (`shareText`, `shareBackup`, FileProvider, prune ekspor).
- `android/app/src/main/AndroidManifest.xml` — izin internet, queries deep link, label TagZero, deklarasi `FileProvider`.
- `android/app/src/main/res/xml/file_paths.xml` — `cache-path` untuk `exports/`.
- `android/app/src/main/res/` — ikon legacy/adaptive/monokrom, splash, style gelap.
- `lib/main.dart` — bootstrap `AppController.load()`, `TagZeroApp`, tema dari controller.
- `lib/core/constants.dart`, `formatters.dart` — `AppInfo`, `Endpoints`, `StorageKeys`, formatter Rupiah/WIB/teks promo.
- `lib/core/design/app_palette.dart`, `app_theme.dart` — token warna dan tipografi.
- `lib/models/` — `catalog_item.dart`, `filter_state.dart`, `filter_preset.dart`, `user_models.dart`.
- `lib/data/seed_catalog.dart` — katalog seed lokal 18 gratis + 18 diskon.
- `lib/services/` — `backup_codec.dart`, `backup_file_picker.dart`, `native_bridge.dart`, `link_launcher.dart`, `parsers.dart`.
- `lib/state/` — `app_controller.dart` (`ChangeNotifier`), `app_scope.dart` (`InheritedNotifier`).
- `lib/ui/` — `app_shell.dart`, `catalog_page.dart`, `account_page.dart`, `settings_page.dart`, `promo_actions.dart`, `widgets/` (common, promo_card, filter_sheet, cart_sheet).
- `test/unit/` — `formatters_test.dart`, `catalog_filter_test.dart`, `backup_codec_test.dart`, `services_test.dart`; `test/widget_test.dart` — alur UI end-to-end.
- `.github/workflows/build-apk.yml` — build APK arm64-v8a berversi.
- `android/key.properties.example` — contoh kredensial lokal.

---

## 5. Push ke GitHub dari Termux

```bash
termux-setup-storage
cd ~/storage/downloads/tagzero   # sesuaikan lokasi folder proyek

# Pastikan file rahasia tidak ikut ter-stage
git init -b main
git add .
git status
# Pastikan tidak ada: key.properties, *.jks, *.keystore, *.b64

git commit -m "TagZero: Bagian 1-3 — fondasi, signing, katalog, filter, backup"
git remote add origin https://github.com/<USERNAME>/<REPO>.git
git push -u origin main
```

Buat repository GitHub kosong lebih dulu (tanpa README/gitignore). Jika diminta password HTTPS, gunakan Personal Access Token. Setelah push, workflow **Build TagZero APK** otomatis berjalan; tanpa secrets APK tetap terbentuk dengan debug signing dan log peringatan. Setelah keempat secrets diisi, jalankan ulang lewat **Re-run** atau **Run workflow**.

---

## 6. Status Tahap

- [x] Bagian 1 — identitas, ikon adaptif/monokrom, splash gelap, fallback native.
- [x] Bagian 2 — signing permanen, workflow berversi, manifest, README.
- [x] Bagian 3 — tiga tab, katalog seed lokal Gratis/Diskon, preset & filter, backup/restore JSON schema v1, salin/bagikan promo, empty state, atribusi, pengujian.
- [ ] Modul live API, kurasi otomatis, penyimpanan aman, sinkronisasi akun, PackageManager, dan custom deep link (ditunda; lihat daftar di atas).
