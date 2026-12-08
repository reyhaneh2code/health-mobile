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

/// Whether plain `http` may be used for [url].
///
/// `https` is always fine. `http` is accepted only for internal hosts
/// (loopback, RFC 1918 / link-local IPv4, `.local`/`.lan`/`.internal` names or
/// single-label names), because Android cannot restrict cleartext by CIDR in
/// `network_security_config.xml` and the server address is chosen at runtime.
bool isCleartextAllowed(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  if (uri.scheme == 'https') return true;
  if (uri.scheme != 'http') return false;
  final host = uri.host.toLowerCase();
  if (host == 'localhost') return true;
  final parts = host.split('.');
  if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null)) {
    final o = parts.map(int.parse).toList();
    if (o.any((n) => n < 0 || n > 255)) return false;
    return o[0] == 10 ||
        o[0] == 127 ||
        (o[0] == 172 && o[1] >= 16 && o[1] <= 31) ||
        (o[0] == 192 && o[1] == 168) ||
        (o[0] == 169 && o[1] == 254);
  }
  if (host.contains(':')) return host == '::1';
  if (parts.length == 1) return true;
  return const [
    'local',
    'lan',
    'internal',
    'home',
    'corp',
  ].contains(parts.last);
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
