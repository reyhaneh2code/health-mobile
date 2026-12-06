import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';

/// Persistent store of the chosen server address.
final serverUrlStoreProvider = Provider<ServerUrlStore>(
  (ref) => SecureServerUrlStore(),
);

/// Address loaded at startup (stored value, else the `API_BASE_URL` define).
/// `main` overrides this after reading the store.
final initialServerUrlProvider = Provider<String>(
  (ref) => ref.watch(appConfigProvider).apiBaseUrl,
);

/// Reads the stored address, falling back to [fallback].
Future<String> loadServerUrl(ServerUrlStore store, String fallback) async {
  final stored = await store.read();
  return (stored != null && stored.isNotEmpty) ? stored : fallback;
}

/// Current server address. Changing it re-points the API client and drops
/// the token issued by the previous server.
class ServerUrlController extends Notifier<String> {
  @override
  String build() => ref.watch(initialServerUrlProvider);

  /// [url] must already be normalized with [normalizeServerUrl].
  Future<void> change(String url) async {
    if (url == state) return;
    await ref.read(authControllerProvider.notifier).signOut(remote: false);
    await ref.read(serverUrlStoreProvider).write(url);
    ref.read(apiClientProvider).baseUrl = url;
    state = url;
  }
}

final serverUrlProvider = NotifierProvider<ServerUrlController, String>(
  ServerUrlController.new,
);
