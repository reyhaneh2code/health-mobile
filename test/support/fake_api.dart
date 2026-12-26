import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/storage/token_store.dart';

/// One request the fake server saw.
class RecordedRequest {
  const RecordedRequest(
    this.method,
    this.path,
    this.headers,
    this.query, [
    this.data,
  ]);
  final String method;
  final String path;
  final Map<String, dynamic> headers;
  final Map<String, dynamic> query;
  final Object? data;
}

/// Route-table HTTP adapter: `fake.on('GET', '/api/user', body: {...})`.
/// Unknown routes answer 404. Headers (e.g. Authorization) are recorded.
class FakeApi implements HttpClientAdapter {
  final _routes = <String, ({int status, Object? body, String? etag})>{};
  final requests = <RecordedRequest>[];

  void on(
    String method,
    String path, {
    int status = 200,
    Object? body,
    String? etag,
  }) {
    _routes['${method.toUpperCase()} $path'] = (
      status: status,
      body: body,
      etag: etag,
    );
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(
      RecordedRequest(
        options.method,
        options.path,
        Map.of(options.headers),
        Map.of(options.queryParameters),
        options.data,
      ),
    );
    final route = _routes['${options.method} ${options.path}'];
    if (route?.etag != null &&
        options.headers['If-None-Match'] == route!.etag) {
      return ResponseBody.fromString('', 304);
    }
    final status = route?.status ?? 404;
    final body = route == null ? {'message': 'Not Found'} : route.body;
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (route?.etag != null) 'etag': [route!.etag!],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// An [ApiClient] wired to a [FakeApi], for repository tests.
({ApiClient client, FakeApi api, MemoryTokenStore store}) makeFakeClient({
  String? token = 'test-token',
}) {
  final api = FakeApi();
  final store = MemoryTokenStore(token);
  final client = ApiClient(
    baseUrl: 'http://fake.invalid',
    tokenStore: store,
    dio: Dio()..httpClientAdapter = api,
  );
  return (client: client, api: api, store: store);
}

/// Like [makeFakeClient] but with a caller-supplied [api] and [store].
({ApiClient client, FakeApi api, MemoryTokenStore store}) makeFakeClientWith(
  FakeApi api,
  MemoryTokenStore store,
) {
  final client = ApiClient(
    baseUrl: 'http://fake.invalid',
    tokenStore: store,
    dio: Dio()..httpClientAdapter = api,
  );
  return (client: client, api: api, store: store);
}
