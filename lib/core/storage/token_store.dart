import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the Sanctum token lives. Never SharedPreferences.
abstract class TokenStore {
  Future<String?> read();

  /// Stores [token]; [expiresAt] (UTC) is its end of life when the server
  /// told us, `null` when unknown (old server or non-expiring tokens).
  Future<void> write(String token, {DateTime? expiresAt});

  /// When the stored token dies, or `null` if unknown.
  Future<DateTime?> readExpiry();

  Future<void> clear();
}

/// Keystore-backed token storage (flutter_secure_storage).
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'auth_token';
  static const _expiryKey = 'auth_token_expires_at';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token, {DateTime? expiresAt}) async {
    await _storage.write(key: _key, value: token);
    if (expiresAt == null) {
      await _storage.delete(key: _expiryKey);
    } else {
      await _storage.write(
        key: _expiryKey,
        value: expiresAt.toUtc().toIso8601String(),
      );
    }
  }

  @override
  Future<DateTime?> readExpiry() async {
    final raw = await _storage.read(key: _expiryKey);
    return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _key);
    await _storage.delete(key: _expiryKey);
  }
}

/// In-memory store for tests.
class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this._token, this._expiresAt]);
  String? _token;
  DateTime? _expiresAt;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token, {DateTime? expiresAt}) async {
    _token = token;
    _expiresAt = expiresAt?.toUtc();
  }

  @override
  Future<DateTime?> readExpiry() async => _expiresAt;

  @override
  Future<void> clear() async {
    _token = null;
    _expiresAt = null;
  }
}
