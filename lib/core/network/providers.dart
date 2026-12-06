import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';

/// Build-time configuration.
final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

/// Secure token storage.
final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

/// Base URL starts from the stored address; `serverUrlProvider` changes it.
final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final client = ApiClient(
    baseUrl: ref.read(initialServerUrlProvider),
    tokenStore: ref.watch(tokenStoreProvider),
    logRequests: config.env == AppEnv.dev,
  );
  ref.onDispose(client.dispose);
  return client;
});
