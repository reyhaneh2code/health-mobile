import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';

/// What login hands back: the bearer token and, when the server says so,
/// when it dies (`expires_at`, or `expires_in` seconds from `now`).
class LoginResult {
  const LoginResult(this.token, [this.expiresAt]);
  final String token;
  final DateTime? expiresAt;
}

/// Reads the expiry from a login/refresh body; `null` when absent.
DateTime? parseTokenExpiry(Object? body, {DateTime? now}) {
  if (body is! Map) return null;
  final at = body['expires_at'];
  if (at is String) {
    final parsed = DateTime.tryParse(at);
    if (parsed != null) return parsed.toUtc();
  }
  final secs = body['expires_in'];
  if (secs is int) {
    return (now ?? DateTime.now()).toUtc().add(Duration(seconds: secs));
  }
  return null;
}

/// Talks to `POST /api/login`.
class AuthRepository {
  AuthRepository(this._client);

  final ApiClient _client;

  /// Returns the Sanctum token (and expiry) or throws [ApiFailure].
  Future<LoginResult> login({
    required String nCode,
    required String password,
  }) async {
    final body = await _client.post(
      '/api/login',
      data: {'n_code': nCode, 'password': password},
    );
    final token = body is Map ? body['token'] : null;
    if (token is! String || token.isEmpty) {
      throw const ApiFailure(
        kind: ApiFailureKind.server,
        message: 'پاسخ سرور نامعتبر است.',
      );
    }
    return LoginResult(token, parseTokenExpiry(body));
  }

  /// `POST /api/logout` (204): revokes only the current token.
  Future<void> logout() async {
    await _client.post('/api/logout');
  }

  /// `GET /api/user`: validates the stored token, returns the raw profile.
  Future<Map<String, dynamic>> fetchUser() async {
    final body = await _client.get('/api/user');
    return body is Map<String, dynamic> ? body : <String, dynamic>{};
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider)),
);
