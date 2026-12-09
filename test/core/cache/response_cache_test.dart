import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/cache/cache_database.dart';
import 'package:hdashboard/core/cache/response_cache.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';

import '../../support/test_container.dart';

class _Adapter implements HttpClientAdapter {
  bool online = true;
  int status = 200;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (!online) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      '{"data":[{"id":1}],"current_page":1,"last_page":3,"total":50}',
      status,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Adapter adapter;
  late MemoryResponseCache cache;
  late List<DateTime?> states;
  late ApiClient client;

  setUp(() {
    adapter = _Adapter();
    cache = MemoryResponseCache();
    states = [];
    client = ApiClient(
      baseUrl: 'http://srv',
      tokenStore: MemoryTokenStore('t'),
      dio: Dio()..httpClientAdapter = adapter,
      cache: cache,
      onCacheState: states.add,
    );
  });

  Future<List<int>> ids({int? page = 1, bool useCache = true}) async {
    final p = await client.getPage(
      '/api/x',
      (j) => j['id']! as int,
      query: {'page': ?page},
      cache: useCache,
    );
    return p.items;
  }

  test('online answers are stored and flag fresh data', () async {
    expect(await ids(), [1]);
    expect(cache.entries.keys, ['/api/x?page=1']);
    expect(states, [null]);
  });

  test('network failure serves the stored page with its sync time', () async {
    await ids();
    adapter.online = false;
    expect(await ids(), [1]);
    expect(states.last, isNotNull);
    expect(states.last, cache.entries['/api/x?page=1']!.syncedAt);
  });

  test('no stored copy: the network failure surfaces', () async {
    adapter.online = false;
    await expectLater(
      ids(),
      throwsA(
        isA<ApiFailure>().having((e) => e.kind, 'kind', ApiFailureKind.network),
      ),
    );
  });

  test('server errors are never masked by the cache', () async {
    await ids();
    adapter.status = 500;
    await expectLater(ids(), throwsA(isA<ApiFailure>()));
  });

  test('later pages and uncached calls bypass the cache', () async {
    await ids(page: 2);
    await ids(useCache: false);
    expect(cache.entries, isEmpty);
  });

  test('cache key sorts the query', () {
    expect(ApiClient.cacheKey('/a', {'b': 1, 'a': 2}), '/a?a=2&b=1');
    expect(ApiClient.cacheKey('/a', null), '/a');
  });

  test('clear removes everything', () async {
    await ids();
    await cache.clear();
    expect(await cache.read('/api/x?page=1'), isNull);
  });

  test('signOut wipes the cache and the offline flag', () async {
    final c = makeContainer(addTearDown: addTearDown, token: 't');
    final mem = c.read(responseCacheProvider) as MemoryResponseCache;
    await mem.write('k', '{}', DateTime.utc(2026));
    c.read(offlineSinceProvider.notifier).set(DateTime.utc(2026));
    await c.read(authControllerProvider.notifier).signOut(remote: false);
    expect(mem.entries, isEmpty);
    expect(c.read(offlineSinceProvider), isNull);
  });

  group('drift store', () {
    late CacheDatabase db;
    late DriftResponseCache store;

    setUp(() {
      db = CacheDatabase(NativeDatabase.memory());
      store = DriftResponseCache(db);
    });
    tearDown(() => db.close());

    test('round trips, overwrites and clears', () async {
      final t = DateTime.utc(2026, 12, 9, 1);
      await store.write('k', '{"a":1}', t);
      await store.write('k', '{"a":2}', t.add(const Duration(minutes: 5)));
      final hit = await store.read('k');
      expect(hit!.body, '{"a":2}');
      expect(hit.syncedAt, t.add(const Duration(minutes: 5)));
      expect(await store.read('other'), isNull);
      await store.clear();
      expect(await store.read('k'), isNull);
    });
  });
}
