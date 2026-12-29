import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Batas penyimpanan rahasia akun. Implementasi nyata memakai Android
/// Keystore lewat flutter_secure_storage; test memakai fake in-memory.
abstract interface class CredentialStore {
  Future<String?> read(String accountId);

  Future<bool> hasCredential(String accountId);

  Future<void> write(String accountId, String secret);

  Future<void> delete(String accountId);
}

/// Implementasi produksi: cipher default v11 (RSA OAEP + AES-GCM).
class FlutterSecureStorageCredentialStore implements CredentialStore {
  FlutterSecureStorageCredentialStore({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  static const String _prefix = 'tagzero.account.';
  static const String _suffix = '.api_key';

  String _keyFor(String accountId) => '$_prefix$accountId$_suffix';

  @override
  Future<String?> read(String accountId) =>
      _storage.read(key: _keyFor(accountId));

  @override
  Future<bool> hasCredential(String accountId) async {
    final value = await read(accountId);
    return value != null && value.trim().isNotEmpty;
  }

  @override
  Future<void> write(String accountId, String secret) =>
      _storage.write(key: _keyFor(accountId), value: secret);

  @override
  Future<void> delete(String accountId) =>
      _storage.delete(key: _keyFor(accountId));
}
