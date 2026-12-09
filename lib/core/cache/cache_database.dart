import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'cache_database.g.dart';

/// One cached API answer: the raw JSON body of a first-page `GET`.
class CacheEntries extends Table {
  /// Path plus sorted query, e.g. `/api/tickets?assigned_to_me=1&page=1`.
  TextColumn get key => text()();

  /// Raw response body (JSON text).
  TextColumn get body => text()();

  /// When the server last answered, UTC milliseconds since epoch.
  IntColumn get syncedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// SQLite store for the offline read cache (tickets, notifications, todos).
@DriftDatabase(tables: [CacheEntries])
class CacheDatabase extends _$CacheDatabase {
  CacheDatabase(super.e);

  /// Opens (lazily) the on-disk database in the app's private directory.
  CacheDatabase.persistent() : super(_openFile());

  @override
  int get schemaVersion => 1;
}

QueryExecutor _openFile() => LazyDatabase(() async {
  final dir = await getApplicationSupportDirectory();
  return NativeDatabase.createInBackground(
    File(p.join(dir.path, 'response_cache.sqlite')),
  );
});
