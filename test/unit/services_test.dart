import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tagzero/core/constants.dart';
import 'package:tagzero/services/parsers.dart';

void main() {
  group('RetryAfterParser', () {
    final now = DateTime.utc(2026, 12, 28, 3);

    test('membaca detik integer', () {
      expect(RetryAfterParser.parse('120', now: now), const Duration(seconds: 120));
      expect(RetryAfterParser.parse(' 45 ', now: now), const Duration(seconds: 45));
      expect(RetryAfterParser.parse('0', now: now), Duration.zero);
      expect(RetryAfterParser.parse('-5', now: now), Duration.zero);
    });

    test('membaca HTTP-date dan mengubahnya menjadi durasi relatif', () {
      final target = now.add(const Duration(minutes: 2, seconds: 30));
      final header = HttpDate.format(target);
      final parsed = RetryAfterParser.parse(header, now: now);
      expect(parsed, const Duration(minutes: 2, seconds: 30));
      expect(RetryAfterParser.retryAt(now, header), target);
    });

    test('HTTP-date di masa lalu menjadi nol', () {
      final header = HttpDate.format(now.subtract(const Duration(minutes: 5)));
      expect(RetryAfterParser.parse(header, now: now), Duration.zero);
    });

    test('null, kosong, atau sampah menghasilkan null', () {
      expect(RetryAfterParser.parse(null, now: now), isNull);
      expect(RetryAfterParser.parse('', now: now), isNull);
      expect(RetryAfterParser.parse('   ', now: now), isNull);
      expect(RetryAfterParser.parse('besok', now: now), isNull);
      expect(RetryAfterParser.parse('12.5', now: now), isNull);
      expect(RetryAfterParser.retryAt(now, null), isNull);
    });
  });

  group('FrankfurterRateParser', () {
    test('membaca field datar rate dari v2 /v2/rate/usd/idr', () {
      final map = jsonDecode(
        '{"date":"2026-12-28","base":"USD","quote":"IDR","rate":18429}',
      ) as Map<String, dynamic>;
      expect(FrankfurterRateParser.parse(map), 18429.0);
    });

    test('fallback ke rates["IDR"] untuk v1 /v1/latest', () {
      expect(
        FrankfurterRateParser.parse(<String, dynamic>{
          'base': 'USD',
          'rates': <String, dynamic>{'IDR': 16234.5},
        }),
        16234.5,
      );
    });

    test('field datar rate diprioritaskan di atas rates', () {
      expect(
        FrankfurterRateParser.parse(<String, dynamic>{
          'rate': 17000,
          'rates': <String, dynamic>{'IDR': 15000},
        }),
        17000.0,
      );
    });

    test('nilai tidak valid menghasilkan null', () {
      expect(FrankfurterRateParser.parse(<String, dynamic>{}), isNull);
      expect(FrankfurterRateParser.parse(<String, dynamic>{'rate': 0}), isNull);
      expect(FrankfurterRateParser.parse(<String, dynamic>{'rate': -1}), isNull);
      expect(
        FrankfurterRateParser.parse(<String, dynamic>{
          'rate': double.nan,
        }),
        isNull,
      );
      expect(
        FrankfurterRateParser.parse(<String, dynamic>{
          'rate': '18429',
        }),
        isNull,
      );
      expect(
        FrankfurterRateParser.parse(<String, dynamic>{
          'rates': <String, dynamic>{'IDR': 'x'},
        }),
        isNull,
      );
      expect(
        FrankfurterRateParser.parse(<String, dynamic>{
          'rates': <String, dynamic>{'EUR': 0.9},
        }),
        isNull,
      );
    });
  });

  group('CheapSharkQuery', () {
    test('default: tanpa lowerPrice, upperPrice 50 (tanpa batas)', () {
      final query = CheapSharkQuery(usdToIdr: 16000);
      expect(query.lowerPrice, isNull);
      expect(query.upperPrice, 50);
      expect(query.toQueryParameters(), <String, String>{'upperPrice': '50'});
      expect(query.toQueryParameters().containsKey('lowerPrice'), isFalse);
    });

    test('min 0 atau negatif: lowerPrice tidak dikirim dan tidak negatif', () {
      for (final min in <int>[0, -1, -50000]) {
        final query = CheapSharkQuery(usdToIdr: 16000, minPriceIdr: min);
        expect(query.lowerPrice, isNull, reason: 'min=$min');
        expect(
          query.toQueryParameters().containsKey('lowerPrice'),
          isFalse,
          reason: 'min=$min',
        );
      }
    });

    test('lowerPrice = ceil(minUsd) - 1 agar harga tepat di batas tetap lolos', () {
      // Rp160.000 = US$10.00 → lowerPrice 9 (API memfilter harga > 9).
      expect(
        CheapSharkQuery(usdToIdr: 16000, minPriceIdr: 160000).lowerPrice,
        9,
      );
      // Rp160.001 = US$10.0000625 → ceil 11 - 1 = 10.
      expect(
        CheapSharkQuery(usdToIdr: 16000, minPriceIdr: 160001).lowerPrice,
        10,
      );
      // Rp320.000 = US$20.00 → 19.
      expect(
        CheapSharkQuery(usdToIdr: 16000, minPriceIdr: 320000).lowerPrice,
        19,
      );
      // Minimum sangat kecil tetap non-negatif.
      final tiny = CheapSharkQuery(usdToIdr: 16000, minPriceIdr: 1);
      expect(tiny.lowerPrice, 0);
      expect(tiny.lowerPrice, greaterThanOrEqualTo(0));
    });

    test('lowerPrice dibatasi integer non-negatif maksimum 49', () {
      final query = CheapSharkQuery(
        usdToIdr: 16000,
        minPriceIdr: 500000000,
      );
      expect(query.lowerPrice, 49);
      expect(query.lowerPrice, isA<int>());
    });

    test('upperPrice dibulatkan ke atas dan >= 50 berarti tanpa batas (50)', () {
      // Rp500.000 / 16000 = 31.25 → 32.
      expect(
        CheapSharkQuery(usdToIdr: 16000, maxPriceIdr: 500000).upperPrice,
        32,
      );
      // Rp800.000 / 16000 = 50 → tepat 50 (tanpa batas).
      expect(
        CheapSharkQuery(usdToIdr: 16000, maxPriceIdr: 800000).upperPrice,
        50,
      );
      // Di atas 50 dipetakan ke 50.
      expect(
        CheapSharkQuery(usdToIdr: 16000, maxPriceIdr: 5000000).upperPrice,
        50,
      );
      // Maksimum sangat kecil minimal 1.
      expect(
        CheapSharkQuery(usdToIdr: 16000, maxPriceIdr: 0).upperPrice,
        1,
      );
      expect(
        CheapSharkQuery(usdToIdr: 16000, maxPriceIdr: 16001).upperPrice,
        2,
      );
    });

    test('semua parameter query adalah string bilangan bulat', () {
      final query = CheapSharkQuery(
        usdToIdr: 18429,
        minPriceIdr: 100000,
        maxPriceIdr: 300000,
      );
      final params = query.toQueryParameters();
      expect(params.keys.toSet(), <String>{'lowerPrice', 'upperPrice'});
      for (final entry in params.entries) {
        expect(entry.value.contains('.'), isFalse, reason: entry.key);
        expect(int.tryParse(entry.value), isNotNull, reason: entry.key);
      }
      expect(query.lowerPrice, isA<int>());
      expect(query.upperPrice, isA<int>());
    });

    test('kurs tidak valid ditolak', () {
      expect(() => CheapSharkQuery(usdToIdr: 0), throwsArgumentError);
      expect(() => CheapSharkQuery(usdToIdr: -1), throwsArgumentError);
      expect(() => CheapSharkQuery(usdToIdr: double.infinity), throwsArgumentError);
    });
  });

  group('Konsistensi endpoint, atribusi & native', () {
    test('GamerPower hanya memakai domain .com', () {
      expect(Endpoints.gamerPowerApiBaseUrl, 'https://www.gamerpower.com/api');
      expect(Endpoints.gamerPowerAttributionUrl, 'https://www.gamerpower.com');
      expect(Endpoints.gamerPowerAttributionUrl.endsWith('.com'), isTrue);
      expect(Endpoints.gamerPowerApiBaseUrl.contains('.net'), isFalse);
    });

    test('tidak ada string gamerpower.net di seluruh lib/', () {
      final dartFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      for (final file in dartFiles) {
        final content = file.readAsStringSync().toLowerCase();
        expect(
          content.contains('gamerpower.net'),
          isFalse,
          reason: 'Ditemukan domain terlarang di ${file.path}',
        );
      }
    });

    test('Frankfurter: API v2 dan atribusi frankfurter.dev', () {
      expect(
        Endpoints.frankfurterUsdIdrUrl,
        'https://api.frankfurter.dev/v2/rate/usd/idr',
      );
      expect(Endpoints.frankfurterAttributionUrl, 'https://frankfurter.dev');
      expect(
        Endpoints.frankfurterApiBaseUrl,
        'https://api.frankfurter.dev',
      );
    });

    test('CheapShark: helper redirect hanya URL browser eksternal', () {
      expect(
        Endpoints.cheapSharkApiBaseUrl,
        'https://www.cheapshark.com/api/1.0',
      );
      expect(Endpoints.cheapSharkAttributionUrl, 'https://www.cheapshark.com');
      expect(
        Endpoints.cheapSharkRedirectUrl('ABC-123'),
        'https://www.cheapshark.com/redirect?dealID=ABC-123',
      );
      expect(
        Endpoints.cheapSharkRedirectUrl('a b&c'),
        'https://www.cheapshark.com/redirect?dealID=a+b%26c',
      );
    });

    test('channel native & versi aplikasi', () {
      expect(AppInfo.nativeChannel, 'com.tagzero.app/native');
      expect(AppInfo.packageId, 'com.tagzero.app');
      expect(AppInfo.name, 'TagZero');
    });
  });

  group('Integrasi native Android (statik)', () {
    test('MainActivity berada di package com.tagzero.app dan punya handler', () {
      final path =
          'android/app/src/main/kotlin/com/tagzero/app/MainActivity.kt';
      expect(File(path).existsSync(), isTrue);
      final source = File(path).readAsStringSync();
      expect(source, contains('package com.tagzero.app'));
      expect(source, contains('com.tagzero.app/native'));
      expect(source, contains('"shareText"'));
      expect(source, contains('"shareBackup"'));
      expect(source, contains('Intent.ACTION_SEND'));
      expect(source, contains('"text/plain"'));
      expect(source, contains('FileProvider.getUriForFile'));
      expect(source, contains('cacheDir'));
      expect(source, contains('"exports"'));
      expect(source, contains('sanitizeBackupFileName'));
      expect(source, contains('pruneOldExports'));
      expect(Directory('android/app/src/main/kotlin/com/example').existsSync(), isFalse);
    });

    test('Manifest mendeklarasikan FileProvider dengan authority applicationId', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(manifest, contains('androidx.core.content.FileProvider'));
      expect(manifest, contains(r'android:authorities="${applicationId}.fileprovider"'));
      expect(manifest, contains('android:exported="false"'));
      expect(manifest, contains('android:grantUriPermissions="true"'));
      expect(manifest, contains('@xml/file_paths'));
      expect(manifest, contains('android.permission.INTERNET'));
      expect(manifest, contains('android:label="TagZero"'));
    });

    test('file_paths.xml mengizinkan cache-path exports/', () {
      final xml = File('android/app/src/main/res/xml/file_paths.xml').readAsStringSync();
      expect(xml, contains('<cache-path'));
      expect(xml, contains('path="exports/"'));
      expect(xml, contains('name="exports"'));
    });

    test('Gradle: applicationId, compileSdk/AGP kompatibel dengan core-ktx 1.16.0', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      final settings = File('android/settings.gradle.kts').readAsStringSync();
      final extension = File(
        '/opt/flutter-sdk/flutter/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt',
      );
      expect(gradle, contains('namespace = "com.tagzero.app"'));
      expect(gradle, contains('applicationId = "com.tagzero.app"'));
      expect(gradle, contains('implementation("androidx.core:core-ktx:1.16.0")'));
      expect(gradle, contains('compileSdk = flutter.compileSdkVersion'));
      expect(settings, contains('id("com.android.application") version "9.3.1"'));
      // AGP 9.3.1 >= 8.6.0; Flutter SDK lokal menetapkan compileSdk 36 (>= 35).
      if (extension.existsSync()) {
        final text = extension.readAsStringSync();
        final match = RegExp(r'val compileSdkVersion: Int = (\d+)').firstMatch(text);
        expect(match, isNotNull);
        expect(int.parse(match!.group(1)!), greaterThanOrEqualTo(35));
      }
    });

    test('Impor JSON memakai FileType.any dan memvalidasi 2 MB', () {
      final picker = File('lib/services/backup_file_picker.dart').readAsStringSync();
      expect(picker, contains('FileType.any'));
      expect(picker, contains('BackupCodec.maxBytes'));
      expect(picker, isNot(contains('FileType.custom')));
      final codec = File('lib/services/backup_codec.dart').readAsStringSync();
      expect(codec, contains('static const int maxBytes = 2 * 1024 * 1024;'));
      expect(codec, contains('.json'));
    });

    test('pubspec tidak mereferensikan PNG fiktif dan tanpa override args', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final yaml = jsonDecode(jsonEncode(pubspec)) as String;
      expect(yaml, contains('assets/branding/'));
      final assetDir = Directory('assets/branding');
      expect(assetDir.existsSync(), isTrue);
      expect(
        assetDir.listSync().whereType<File>().where((f) => f.path.endsWith('.png')),
        isNotEmpty,
      );
      expect(pubspec.contains('dependency_overrides'), isFalse);
      expect(pubspec, contains('shared_preferences:'));
      expect(pubspec, contains('file_picker:'));
      expect(pubspec, contains('url_launcher:'));
    });
  });
}
