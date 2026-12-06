import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Normalizes user input to an API base URL like `http://10.0.0.5:8000`.
///
/// Returns `null` when the input is not a valid http(s) address. A missing
/// scheme defaults to `http` (internal-network installs), a trailing `/` and
/// a trailing `/api` are dropped because the client adds `/api/...` itself.
String? normalizeServerUrl(String input) {
  var value = input.trim();
  if (value.isEmpty || value.contains(RegExp(r'\s'))) return null;
  if (!value.contains('://')) value = 'http://$value';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  var path = uri.path;
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  if (path.endsWith('/api')) path = path.substring(0, path.length - 4);
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: path,
  ).toString();
}

/// Persists the user-chosen server address.
abstract class ServerUrlStore {
  Future<String?> read();
  Future<void> write(String url);
}

/// Stored in secure storage too, to avoid another storage dependency.
class SecureServerUrlStore implements ServerUrlStore {
  SecureServerUrlStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'server_url';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String url) => _storage.write(key: _key, value: url);
}

/// In-memory store for tests.
class MemoryServerUrlStore implements ServerUrlStore {
  MemoryServerUrlStore([this._url]);
  String? _url;

  @override
  Future<String?> read() async => _url;

  @override
  Future<void> write(String url) async => _url = url;
}
