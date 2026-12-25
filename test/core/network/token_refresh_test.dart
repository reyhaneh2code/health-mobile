import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_repository.dart';

/// Scripted server: a request is answered by the first handler for its path.
class _Server implements HttpClientAdapter {
  final log = <String>[];
  final auth = <String?>[];
  final handlers =
      <String, ({int status, Object? body, Duration delay}) Function(int n)>{};
  final counts = <String, int>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final key = '${options.method} ${options.path}';
    log.add(key);
    auth.add(options.headers['Authorization'] as String?);
    final n = counts[key] = (counts[key] ?? 0) + 1;
    final h = handlers[key];
    final r = h == null
        ? (status: 404, body: <String, Object?>{}, delay: Duration.zero)
        : h(n);
    if (r.delay > Duration.zero) await Future<void>.delayed(r.delay);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({int status, Object? body, Duration delay}) _ok(Object? body) =>
    (status: 200, body: body, delay: Duration.zero);

void main() {
  final now = DateTime.utc(2026, 12, 26, 12);
  late _Server server;
  late MemoryTokenStore store;
  late ApiClient client;
  var unauthorized = 0;

  void build({required DateTime? expiry, String token = 'old'}) {
    server = _Server();
    store = MemoryTokenStore(token, expiry);
    unauthorized = 0;
    client = ApiClient(
      baseUrl: 'http://fake.invalid',
      tokenStore: store,
      dio: Dio()..httpClientAdapter = server,
      clock: () => now,
    );
    client.onUnauthorized.listen((_) => unauthorized++);
  }

  Map<String, Object?> refreshed() => {
    'token': 'new',
    'expires_at': now.add(const Duration(hours: 24)).toIso8601String(),
    'expires_in': 86400,
  };

  test('refreshes before the request inside the last 50 minutes', () async {
    build(expiry: now.add(const Duration(minutes: 30)));
    server.handlers['POST /api/token/refresh'] = (_) => _ok(refreshed());
    server.handlers['GET /api/user'] = (_) => _ok({'id': 1});
    expect(await client.get('/api/user'), {'id': 1});
    expect(server.log, ['POST /api/token/refresh', 'GET /api/user']);
    expect(server.auth, ['Bearer old', 'Bearer new']);
    expect(await store.read(), 'new');
    expect(await store.readExpiry(), now.add(const Duration(hours: 24)));
  });

  test(
    'does not refresh early, when expired, or with unknown expiry',
    () async {
      for (final expiry in [
        now.add(const Duration(hours: 5)),
        now.subtract(const Duration(minutes: 1)),
        null,
      ]) {
        build(expiry: expiry);
        server.handlers['GET /api/user'] = (_) => _ok({'id': 1});
        await client.get('/api/user');
        expect(server.log, ['GET /api/user'], reason: '$expiry');
      }
    },
  );

  test('concurrent requests share one refresh', () async {
    build(expiry: now.add(const Duration(minutes: 10)));
    server.handlers['POST /api/token/refresh'] = (_) => (
      status: 200,
      body: refreshed(),
      delay: const Duration(milliseconds: 20),
    );
    server.handlers['GET /api/user'] = (_) => _ok({'id': 1});
    await Future.wait([
      client.get('/api/user'),
      client.get('/api/user'),
      client.get('/api/user'),
    ]);
    expect(server.counts['POST /api/token/refresh'], 1);
    expect(server.auth.where((a) => a == 'Bearer new').length, 3);
  });

  test('a failed proactive refresh (400) keeps the old token', () async {
    build(expiry: now.add(const Duration(minutes: 30)));
    server.handlers['POST /api/token/refresh'] = (_) =>
        (status: 400, body: {'message': 'too early'}, delay: Duration.zero);
    server.handlers['GET /api/user'] = (_) => _ok({'id': 1});
    expect(await client.get('/api/user'), {'id': 1});
    expect(await store.read(), 'old');
    expect(unauthorized, 0);
  });

  test('a 401 triggers one refresh and one retry', () async {
    build(expiry: now.add(const Duration(hours: 3)));
    server.handlers['GET /api/user'] = (n) => n == 1
        ? (status: 401, body: {'message': 'x'}, delay: Duration.zero)
        : _ok({'id': 1});
    server.handlers['POST /api/token/refresh'] = (_) => _ok(refreshed());
    expect(await client.get('/api/user'), {'id': 1});
    expect(server.log, [
      'GET /api/user',
      'POST /api/token/refresh',
      'GET /api/user',
    ]);
    expect(unauthorized, 0);
  });

  test('a second 401 after the retry ends the session', () async {
    build(expiry: now.add(const Duration(hours: 3)));
    server.handlers['GET /api/user'] = (_) =>
        (status: 401, body: {'message': 'x'}, delay: Duration.zero);
    server.handlers['POST /api/token/refresh'] = (_) => _ok(refreshed());
    await expectLater(client.get('/api/user'), throwsA(anything));
    expect(server.counts['POST /api/token/refresh'], 1);
    expect(unauthorized, 1);
  });

  test('401 on refresh itself ends the session', () async {
    build(expiry: now.add(const Duration(hours: 3)));
    server.handlers['GET /api/user'] = (_) =>
        (status: 401, body: {'message': 'x'}, delay: Duration.zero);
    server.handlers['POST /api/token/refresh'] = (_) =>
        (status: 401, body: {'message': 'x'}, delay: Duration.zero);
    await expectLater(client.get('/api/user'), throwsA(anything));
    expect(unauthorized, greaterThanOrEqualTo(1));
  });

  test('401 with unknown expiry or login 401 is not retried', () async {
    build(expiry: null);
    server.handlers['GET /api/user'] = (_) =>
        (status: 401, body: {'message': 'x'}, delay: Duration.zero);
    await expectLater(client.get('/api/user'), throwsA(anything));
    expect(server.log, ['GET /api/user']);
    expect(unauthorized, 1);
  });

  test('a token rotated meanwhile is reused without another refresh', () async {
    build(expiry: now.add(const Duration(hours: 3)));
    server.handlers['GET /api/user'] = (n) {
      if (n == 1) {
        unawaited(
          store.write('rotated', expiresAt: now.add(const Duration(hours: 24))),
        );
        return (status: 401, body: {'message': 'x'}, delay: Duration.zero);
      }
      return _ok({'id': 1});
    };
    expect(await client.get('/api/user'), {'id': 1});
    expect(server.counts['POST /api/token/refresh'], isNull);
    expect(server.auth.last, 'Bearer rotated');
  });

  test('parseTokenExpiry reads expires_at, else expires_in', () {
    expect(
      parseTokenExpiry({'expires_at': '2026-12-27T10:00:00.000000Z'}),
      DateTime.utc(2026, 12, 27, 10),
    );
    expect(
      parseTokenExpiry({'expires_in': 60}, now: now),
      now.add(const Duration(seconds: 60)),
    );
    expect(parseTokenExpiry({'expires_at': null, 'expires_in': null}), isNull);
    expect(parseTokenExpiry(null), isNull);
  });
}
