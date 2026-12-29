import 'package:flutter/services.dart'
    show MethodChannel, MissingPluginException, PlatformException;

import '../core/constants.dart';

class NativeShareException implements Exception {
  const NativeShareException(this.message);

  final String message;

  @override
  String toString() => message;
}

class InstalledGame {
  const InstalledGame({
    required this.appName,
    required this.packageName,
    required this.versionName,
  });

  final String appName;
  final String packageName;
  final String versionName;
}

class NativeScanException implements Exception {
  const NativeScanException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Jembatan ke MethodChannel `com.tagzero.app/native` di `MainActivity.kt`.
class NativeBridge {
  NativeBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(AppInfo.nativeChannel);

  final MethodChannel _channel;

  /// Bagikan teks promo lewat `Intent.ACTION_SEND` (`text/plain`).
  Future<void> shareText(String text, {String? subject}) async {
    final arguments = <String, dynamic>{'text': text};
    if (subject != null) arguments['subject'] = subject;
    try {
      await _channel.invokeMethod<void>('shareText', arguments);
    } on MissingPluginException {
      throw const NativeShareException(
        'Fitur bagikan hanya tersedia di aplikasi Android.',
      );
    } on PlatformException catch (error) {
      throw NativeShareException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Gagal membagikan teks promo.',
      );
    }
  }

  /// Pindai aplikasi berkategori game di perangkat (opt-in, lokal saja).
  Future<List<InstalledGame>> scanInstalledGames() async {
    final Object? raw;
    try {
      raw = await _channel.invokeMethod<Object?>('scanInstalledGames');
    } on MissingPluginException {
      throw const NativeScanException(
        'Pemindaian game hanya tersedia di aplikasi Android.',
      );
    } on PlatformException catch (error) {
      throw NativeScanException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Gagal memindai game di perangkat.',
      );
    }
    if (raw is! List) return const <InstalledGame>[];
    final result = <InstalledGame>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final appName = item['appName'];
      final packageName = item['packageName'];
      final versionName = item['versionName'];
      if (appName is! String ||
          appName.trim().isEmpty ||
          packageName is! String ||
          packageName.trim().isEmpty) {
        continue;
      }
      result.add(
        InstalledGame(
          appName: appName.trim(),
          packageName: packageName.trim(),
          versionName: versionName is String ? versionName.trim() : '',
        ),
      );
    }
    return List<InstalledGame>.unmodifiable(result);
  }

  /// Tulis backup ke `cacheDir/exports/` lalu bagikan lewat FileProvider.
  Future<void> shareBackup({
    required String json,
    required String fileName,
  }) async {
    try {
      await _channel.invokeMethod<void>('shareBackup', <String, dynamic>{
        'json': json,
        'fileName': fileName,
      });
    } on MissingPluginException {
      throw const NativeShareException(
        'Fitur bagikan backup hanya tersedia di aplikasi Android.',
      );
    } on PlatformException catch (error) {
      throw NativeShareException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'Gagal membagikan berkas backup.',
      );
    }
  }
}
