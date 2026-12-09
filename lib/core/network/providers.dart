import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/cache/cache_database.dart';
import 'package:hdashboard/core/cache/response_cache.dart';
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

/// Offline read cache (drift/SQLite), opened on first use.
final responseCacheProvider = Provider<ResponseCache>((ref) {
  final db = CacheDatabase.persistent();
  ref.onDispose(() => unawaited(db.close()));
  return DriftResponseCache(db);
});

/// Set while a list on screen came from the cache: when the server last
/// answered. `null` means data is fresh.
class OfflineSince extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  /// Replaces the value.
  // ignore: use_setters_to_change_properties, setter would need a getter
  void set(DateTime? value) => state = value;
}

final offlineSinceProvider = NotifierProvider<OfflineSince, DateTime?>(
  OfflineSince.new,
);

/// Base URL starts from the stored address; `serverUrlProvider` changes it.
final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  final client = ApiClient(
    baseUrl: ref.read(initialServerUrlProvider),
    tokenStore: ref.watch(tokenStoreProvider),
    logRequests: config.env == AppEnv.dev,
    cache: ref.watch(responseCacheProvider),
    onCacheState: (at) => ref.read(offlineSinceProvider.notifier).set(at),
  );
  ref.onDispose(client.dispose);
  return client;
});
