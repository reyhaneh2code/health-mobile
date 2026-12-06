import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:http_mock_adapter/http_mock_adapter.dart';

class _StubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '{"message":"Too Many Attempts."}',
    429,
    headers: {
      'retry-after': ['7'],
      'x-request-id': ['rid-1'],
      'content-type': ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  late Dio dio;
  late DioAdapter adapter;
  late ApiClient client;
  late MemoryTokenStore store;

  setUp(() {
    dio = Dio();
    adapter = DioAdapter(dio: dio);
    store = MemoryTokenStore('tok');
    client = ApiClient(baseUrl: 'http://srv', tokenStore: store, dio: dio);
  });

  Future<ApiFailure> failureOf(Future<Object?> f) async {
    try {
      await f;
    } on ApiFailure catch (e) {
      return e;
    }
    throw StateError('no failure');
  }

  test('adds bearer token and Accept header', () async {
    adapter.onGet(
      '/api/user',
      (s) => s.reply(200, {'id': 1}),
      headers: {'Authorization': 'Bearer tok', 'Accept': 'application/json'},
    );
    expect(await client.get('/api/user'), {'id': 1});
  });

  test('401 emits unauthorized event', () async {
    adapter.onGet('/a', (s) => s.reply(401, {'message': 'Unauthenticated.'}));
    final events = <void>[];
    client.onUnauthorized.listen(events.add);
    final f = await failureOf(client.get('/a'));
    await Future<void>.delayed(Duration.zero);
    expect(f.kind, ApiFailureKind.unauthorized);
    expect(events, hasLength(1));
  });

  test('403 keeps server message', () async {
    adapter.onGet(
      '/a',
      (s) => s.reply(403, {'message': 'Unit not accessible.'}),
    );
    final f = await failureOf(client.get('/a'));
    expect(f.kind, ApiFailureKind.forbidden);
    expect(f.serverMessage, 'Unit not accessible.');
  });

  test('404', () async {
    adapter.onGet('/a', (s) => s.reply(404, {'message': 'x'}));
    expect((await failureOf(client.get('/a'))).kind, ApiFailureKind.notFound);
  });

  test('422 field errors', () async {
    adapter.onPost(
      '/a',
      (s) => s.reply(422, {
        'message': 'bad',
        'errors': {
          'title': ['required', 'too short'],
        },
      }),
      data: <String, dynamic>{},
    );
    final f = await failureOf(client.post('/a', data: <String, dynamic>{}));
    expect(f.kind, ApiFailureKind.validation);
    expect(f.fieldError('title'), 'required');
    expect(f.fieldErrors['title'], hasLength(2));
    expect(f.fieldError('other'), isNull);
  });

  test('429 reads Retry-After', () async {
    final d = Dio()..httpClientAdapter = _StubAdapter();
    final c = ApiClient(baseUrl: 'http://srv', tokenStore: store, dio: d);
    final f = await failureOf(c.get('/a'));
    expect(f.kind, ApiFailureKind.rateLimited);
    expect(f.retryAfter, const Duration(seconds: 7));
    expect(f.requestId, 'rid-1');
  });

  test('network error and timeout', () async {
    adapter.onGet(
      '/a',
      (s) => s.throws(
        0,
        DioException(
          requestOptions: RequestOptions(path: '/a'),
          type: DioExceptionType.connectionTimeout,
        ),
      ),
    );
    final f = await failureOf(client.get('/a'));
    expect(f.kind, ApiFailureKind.network);
    expect(f.message, 'اتصال به سرور برقرار نشد');
  });

  test('500 maps to server', () async {
    adapter.onGet('/a', (s) => s.reply(500, 'boom'));
    expect((await failureOf(client.get('/a'))).kind, ApiFailureKind.server);
  });

  test('shape 1: {success, data} object', () async {
    adapter.onGet(
      '/t',
      (s) => s.reply(200, {
        'success': true,
        'data': {'id': 5},
      }),
    );
    expect(await client.getOne('/t', (j) => j['id']), 5);
  });

  test('shape 2: laravel flat paginator', () async {
    adapter.onGet(
      '/l',
      (s) => s.reply(200, {
        'data': [
          {'id': 1},
          {'id': 2},
        ],
        'current_page': 1,
        'last_page': 3,
        'total': 45,
        'links': <String, dynamic>{},
      }),
    );
    final p = await client.getPage('/l', (j) => j['id']);
    expect(p.items, [1, 2]);
    expect([p.currentPage, p.lastPage, p.total], [1, 3, 45]);
    expect(p.hasMore, isTrue);
  });

  test('shape 2b: resource collection with meta', () async {
    adapter.onGet(
      '/l',
      (s) => s.reply(200, {
        'data': [
          {'id': 1},
        ],
        'links': <String, dynamic>{},
        'meta': {'current_page': 2, 'last_page': 2, 'total': 21},
      }),
    );
    final p = await client.getPage('/l', (j) => j['id']);
    expect([p.currentPage, p.lastPage, p.total], [2, 2, 21]);
    expect(p.hasMore, isFalse);
  });

  test('shape 3: custom {data, meta}', () async {
    adapter.onGet(
      '/l',
      (s) => s.reply(200, {
        'data': [
          {'id': 9},
        ],
        'meta': {'current_page': 1, 'last_page': 1, 'per_page': 20, 'total': 1},
      }),
    );
    final p = await client.getPage('/l', (j) => j['id']);
    expect(p.items, [9]);
    expect(p.total, 1);
  });

  test('logs without token', () async {
    final lines = <String>[];
    final d = Dio();
    DioAdapter(dio: d).onGet('/x', (s) => s.reply(200, <String, dynamic>{}));
    final c = ApiClient(
      baseUrl: 'http://srv',
      tokenStore: store,
      dio: d,
      logRequests: true,
      logger: lines.add,
    );
    await c.get('/x');
    expect(lines.single, contains('GET /x -> 200'));
    expect(lines.single, isNot(contains('tok')));
  });
}
