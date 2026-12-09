import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:hdashboard/core/cache/response_cache.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/paginated.dart';
import 'package:hdashboard/core/storage/token_store.dart';

/// Shared HTTP client: bearer token, error mapping, response shapes.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required TokenStore tokenStore,
    Dio? dio,
    bool logRequests = false,
    void Function(String line)? logger,
    this._cache,
    this._onCacheState,
  }) : dio = dio ?? Dio() {
    this.dio.options
      ..baseUrl = baseUrl
      ..connectTimeout = const Duration(seconds: 10)
      ..sendTimeout = const Duration(seconds: 20)
      ..receiveTimeout = const Duration(seconds: 20)
      ..headers['Accept'] = 'application/json';
    this.dio.interceptors.add(_AuthInterceptor(tokenStore, _unauthorized));
    if (logRequests) {
      this.dio.interceptors.add(_LogInterceptor(logger ?? debugPrint));
    }
  }

  final Dio dio;
  final ResponseCache? _cache;
  final void Function(DateTime? servedFrom)? _onCacheState;
  final _unauthorized = StreamController<void>.broadcast();

  /// Fires on every 401 so the session layer (#11) can log the user out.
  Stream<void> get onUnauthorized => _unauthorized.stream;

  /// Changes the server address (see #7).
  set baseUrl(String value) => dio.options.baseUrl = value;
  String get baseUrl => dio.options.baseUrl;

  /// `GET` returning the decoded body.
  Future<Object?> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => dio.get<Object?>(path, queryParameters: query));

  /// `POST` returning the decoded body.
  Future<Object?> post(String path, {Object? data}) =>
      _send(() => dio.post<Object?>(path, data: data));

  /// `PUT` returning the decoded body.
  Future<Object?> put(String path, {Object? data}) =>
      _send(() => dio.put<Object?>(path, data: data));

  /// `PATCH` returning the decoded body.
  Future<Object?> patch(String path, {Object? data}) =>
      _send(() => dio.patch<Object?>(path, data: data));

  /// `DELETE` returning the decoded body.
  Future<Object?> delete(String path, {Object? data}) =>
      _send(() => dio.delete<Object?>(path, data: data));

  /// `POST` of a multipart form (attachment upload). [onSendProgress]
  /// reports bytes sent / total; [cancelToken] aborts the request.
  Future<Object?> postForm(
    String path,
    FormData data, {
    void Function(int sent, int total)? onSendProgress,
    CancelToken? cancelToken,
  }) => _send(
    () => dio.post<Object?>(
      path,
      data: data,
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
    ),
  );

  /// `GET` of a binary body (attachments). The response is never cached by
  /// this client; the server answers `no-store`.
  Future<Uint8List> getBytes(String path) async {
    try {
      final res = await dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': '*/*'},
        ),
      );
      return Uint8List.fromList(res.data ?? const []);
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  /// `GET` of a single object, unwrapping `{success, data}`.
  Future<T> getOne<T>(
    String path,
    T Function(Map<String, dynamic> json) parse, {
    Map<String, dynamic>? query,
  }) async {
    final body = unwrapData(await get(path, query: query));
    final map = body is Map<String, dynamic> && body['data'] is Map
        ? body['data'] as Map<String, dynamic>
        : body! as Map<String, dynamic>;
    return parse(map);
  }

  /// `GET` of a list in any of the three supported shapes.
  ///
  /// With [cache] set (offline read cache, #39) the first page's raw body is
  /// stored after every success; when the network is unreachable the stored
  /// body is served instead and the cache-state callback receives its sync
  /// time. Only connection failures fall back: server and auth errors still
  /// surface.
  Future<Paginated<T>> getPage<T>(
    String path,
    T Function(Map<String, dynamic> json) parse, {
    Map<String, dynamic>? query,
    bool cache = false,
  }) async {
    final store = _cache;
    final cacheable =
        cache &&
        store != null &&
        (query?['page'] == null || query?['page'] == 1);
    if (!cacheable) {
      return Paginated.fromJson(
        unwrapData(await get(path, query: query)),
        parse,
      );
    }
    final key = cacheKey(path, query);
    try {
      final body = await get(path, query: query);
      _onCacheState?.call(null);
      try {
        await store.write(key, jsonEncode(body), DateTime.now().toUtc());
      } on Object {
        // A full disk must not break an online answer.
      }
      return Paginated.fromJson(unwrapData(body), parse);
    } on ApiFailure catch (e) {
      if (e.kind != ApiFailureKind.network) rethrow;
      final hit = await store.read(key);
      if (hit == null) rethrow;
      _onCacheState?.call(hit.syncedAt);
      return Paginated.fromJson(unwrapData(jsonDecode(hit.body)), parse);
    }
  }

  /// Stable cache key: path plus query sorted by name.
  @visibleForTesting
  static String cacheKey(String path, Map<String, dynamic>? query) {
    if (query == null || query.isEmpty) return path;
    final keys = query.keys.toList()..sort();
    return '$path?${[for (final k in keys) '$k=${query[k]}'].join('&')}';
  }

  Future<Object?> _send(Future<Response<Object?>> Function() call) async {
    try {
      return (await call()).data;
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

  void dispose() => unawaited(_unauthorized.close());
}

/// Maps any [DioException] to an [ApiFailure].
ApiFailure mapDioException(DioException e) {
  final res = e.response;
  if (res == null) {
    return const ApiFailure(
      kind: ApiFailureKind.network,
      message: 'اتصال به سرور برقرار نشد',
    );
  }
  final status = res.statusCode ?? 0;
  final body = res.data;
  final serverMessage = body is Map && body['message'] is String
      ? body['message'] as String
      : null;
  final requestId = res.headers.value('x-request-id');

  ApiFailure make(
    ApiFailureKind kind,
    String message, {
    Map<String, List<String>> fieldErrors = const {},
    Duration? retryAfter,
  }) => ApiFailure(
    kind: kind,
    message: message,
    statusCode: status,
    fieldErrors: fieldErrors,
    retryAfter: retryAfter,
    requestId: requestId,
    serverMessage: serverMessage,
  );

  switch (status) {
    case 401:
      return make(
        ApiFailureKind.unauthorized,
        'نشست شما منقضی شده است. دوباره وارد شوید.',
      );
    case 403:
      return make(ApiFailureKind.forbidden, 'به این بخش دسترسی ندارید.');
    case 404:
      return make(ApiFailureKind.notFound, 'مورد درخواستی پیدا نشد.');
    case 422:
      return make(
        ApiFailureKind.validation,
        serverMessage ?? 'اطلاعات واردشده معتبر نیست.',
        fieldErrors: _fieldErrors(body),
      );
    case 429:
      final secs = int.tryParse(res.headers.value('retry-after') ?? '');
      return make(
        ApiFailureKind.rateLimited,
        'چند لحظه صبر کنید و دوباره تلاش کنید.',
        retryAfter: secs == null ? null : Duration(seconds: secs),
      );
    default:
      return make(
        ApiFailureKind.server,
        'خطایی در سرور رخ داد. بعداً دوباره تلاش کنید.',
      );
  }
}

Map<String, List<String>> _fieldErrors(Object? body) {
  if (body is! Map || body['errors'] is! Map) return const {};
  return {
    for (final entry in (body['errors'] as Map).entries)
      entry.key.toString(): [
        if (entry.value is List)
          ...(entry.value as List).map((v) => v.toString())
        else
          entry.value.toString(),
      ],
  };
}

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor(this._store, this._unauthorized);

  final TokenStore _store;
  final StreamController<void> _unauthorized;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _store.read();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401 && !_unauthorized.isClosed) {
      _unauthorized.add(null);
    }
    handler.next(err);
  }
}

/// Logs method, URL, status and `X-Request-Id`; never headers or bodies.
class _LogInterceptor extends Interceptor {
  _LogInterceptor(this._log);

  final void Function(String line) _log;

  @override
  void onResponse(Response<dynamic> r, ResponseInterceptorHandler handler) {
    _log(_line(r.requestOptions, r.statusCode, r.headers));
    handler.next(r);
  }

  @override
  void onError(DioException e, ErrorInterceptorHandler handler) {
    _log(_line(e.requestOptions, e.response?.statusCode, e.response?.headers));
    handler.next(e);
  }

  String _line(RequestOptions o, int? status, Headers? headers) {
    final id = headers?.value('x-request-id');
    return '[api] ${o.method} ${o.uri.path} -> ${status ?? 'ERR'}'
        '${id == null ? '' : ' (req $id)'}';
  }
}
