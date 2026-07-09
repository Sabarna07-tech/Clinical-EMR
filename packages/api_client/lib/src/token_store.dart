import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the session's JWTs live.
///
/// Abstracted behind an interface so [AuthHttpClient] can be unit-tested without
/// the secure-storage platform channel.
abstract class TokenStore {
  Future<String?> readAccessToken();

  Future<String?> readRefreshToken();

  /// Persists a new access token, plus a rotated refresh token when the backend
  /// returns one.
  Future<void> saveTokens({required String accessToken, String? refreshToken});

  /// Drops both tokens — the session is over.
  Future<void> clear();
}

/// Production store backed by [FlutterSecureStorage].
///
/// The key names match what the auth repository and provider already write, so
/// existing sessions keep working.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const String accessTokenKey = 'jwt_token';
  static const String refreshTokenKey = 'refresh_token';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readAccessToken() => _storage.read(key: accessTokenKey);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: refreshTokenKey);

  @override
  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _storage.write(key: accessTokenKey, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: refreshTokenKey, value: refreshToken);
    }
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: refreshTokenKey);
  }
}
