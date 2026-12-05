import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists only the refresh token, in the platform secure store
/// (Keychain on iOS, EncryptedSharedPreferences/Keystore on Android).
///
/// Web note: browsers have no hardware-backed secret store. flutter_secure_storage
/// encrypts the value with WebCrypto before writing it to localStorage, which still
/// exposes it to script running in the page (XSS). The access token is kept in memory
/// only and the refresh token is short-lived and rotated on every use, which limits
/// the impact. This trade-off is documented in docs/SECURITY.md.
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  final FlutterSecureStorage _storage;
  static const _refreshKey = 'hrh.refresh_token';

  Future<String?> readRefreshToken() async {
    try {
      return await _storage.read(key: _refreshKey);
    } catch (_) {
      return null; // corrupted/unsupported store: behave as signed out
    }
  }

  Future<void> writeRefreshToken(String token) => _storage.write(key: _refreshKey, value: token);

  Future<void> clear() async {
    try {
      await _storage.delete(key: _refreshKey);
    } catch (_) {}
  }
}
