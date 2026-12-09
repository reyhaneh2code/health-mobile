import 'package:hdashboard/core/cache/cache_database.dart';

/// A cached response body and when the server produced it.
class CachedResponse {
  const CachedResponse({required this.body, required this.syncedAt});

  final String body;
  final DateTime syncedAt;
}

/// Offline read cache for list endpoints. Holds no write queue: only the
/// last good answer of a `GET`. Emptied completely on logout.
abstract class ResponseCache {
  Future<CachedResponse?> read(String key);

  Future<void> write(String key, String body, DateTime syncedAt);

  /// Removes every entry (logout, session expiry, server change).
  Future<void> clear();
}

/// [ResponseCache] backed by drift/SQLite.
class DriftResponseCache implements ResponseCache {
  DriftResponseCache(this._db);

  final CacheDatabase _db;

  @override
  Future<CachedResponse?> read(String key) async {
    final row = await (_db.select(
      _db.cacheEntries,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    if (row == null) return null;
    return CachedResponse(
      body: row.body,
      syncedAt: DateTime.fromMillisecondsSinceEpoch(
        row.syncedAt,
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> write(String key, String body, DateTime syncedAt) => _db
      .into(_db.cacheEntries)
      .insertOnConflictUpdate(
        CacheEntriesCompanion.insert(
          key: key,
          body: body,
          syncedAt: syncedAt.toUtc().millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> clear() => _db.delete(_db.cacheEntries).go();
}

/// In-memory [ResponseCache] for tests and as a safe default.
class MemoryResponseCache implements ResponseCache {
  final Map<String, CachedResponse> entries = {};

  @override
  Future<CachedResponse?> read(String key) async => entries[key];

  @override
  Future<void> write(String key, String body, DateTime syncedAt) async {
    entries[key] = CachedResponse(body: body, syncedAt: syncedAt);
  }

  @override
  Future<void> clear() async => entries.clear();
}
