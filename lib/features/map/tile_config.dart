import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hdashboard/core/config/server_url.dart';

/// Public OSM tiles: only a fallback for networks with internet access.
/// Internal deployments should set their own tile server (`TILE_URL` define
/// or the map settings dialog), see docs/map.md.
const osmTileTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Validates a user-entered tile URL template. Returns the cleaned template
/// or `null` when it is not usable: it needs `http(s)`, the `{z}`, `{x}` and
/// `{y}` placeholders, and plain `http` only for internal hosts.
String? normalizeTileTemplate(String input) {
  final value = input.trim();
  if (value.isEmpty || value.contains(RegExp(r'\s'))) return null;
  for (final p in const ['{z}', '{x}', '{y}']) {
    if (!value.contains(p)) return null;
  }
  // Placeholders are not valid host characters; swap them to test the URL.
  final probe = value.replaceAll(RegExp(r'\{[a-z]\}'), '0');
  final uri = Uri.tryParse(probe);
  if (uri == null || uri.host.isEmpty) return null;
  if (!isCleartextAllowed(probe)) return null;
  return value;
}

/// Persists the tile template.
abstract class TileUrlStore {
  Future<String?> read();
  Future<void> write(String? template);
}

/// Secure-storage backed store (same dependency as the server address).
class SecureTileUrlStore implements TileUrlStore {
  SecureTileUrlStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'tile_url';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? template) => template == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: template);
}

/// In-memory store for tests.
class MemoryTileUrlStore implements TileUrlStore {
  MemoryTileUrlStore([this._value]);
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String? template) async => _value = template;
}

final tileUrlStoreProvider = Provider<TileUrlStore>(
  (ref) => SecureTileUrlStore(),
);

/// Build-time default (`--dart-define=TILE_URL=...`), else OSM.
final defaultTileUrlProvider = Provider<String>((ref) {
  const fromEnv = String.fromEnvironment('TILE_URL');
  return normalizeTileTemplate(fromEnv) ?? osmTileTemplate;
});

/// The active tile template: the stored one, else the default.
class TileUrlController extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final stored = await ref.watch(tileUrlStoreProvider).read();
    final valid = stored == null ? null : normalizeTileTemplate(stored);
    return valid ?? ref.watch(defaultTileUrlProvider);
  }

  /// Saves [input]; an empty value resets to the default. Returns false when
  /// the template is invalid.
  Future<bool> change(String input) async {
    final store = ref.read(tileUrlStoreProvider);
    if (input.trim().isEmpty) {
      await store.write(null);
      ref.invalidateSelf();
      return true;
    }
    final valid = normalizeTileTemplate(input);
    if (valid == null) return false;
    await store.write(valid);
    ref.invalidateSelf();
    return true;
  }
}

final tileUrlProvider = AsyncNotifierProvider<TileUrlController, String>(
  TileUrlController.new,
);
