import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';

/// Talks to `POST /api/login`.
class AuthRepository {
  AuthRepository(this._client);

  final ApiClient _client;

  /// Returns the Sanctum token or throws [ApiFailure].
  Future<String> login({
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
    return token;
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
