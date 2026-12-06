import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/storage/token_store.dart';

/// Build-time configuration.
final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

/// Secure token storage.
final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

/// Shared API client. The base URL becomes user-configurable in #7.
final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final client = ApiClient(
    baseUrl: config.apiBaseUrl,
    tokenStore: ref.watch(tokenStoreProvider),
    logRequests: config.env == AppEnv.dev,
  );
  ref.onDispose(client.dispose);
  return client;
});
