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
    DateTime Function()? clock,
    this._cache,
    this._onCacheState,
  }) : dio = dio ?? Dio() {
    this.dio.options
      ..baseUrl = baseUrl
      ..connectTimeout = const Duration(seconds: 10)
      ..sendTimeout = const Duration(seconds: 20)
      ..receiveTimeout = const Duration(seconds: 20)
      ..headers['Accept'] = 'application/json';
    this.dio.interceptors.add(
      _AuthInterceptor(
        tokenStore,
        _unauthorized,
        this.dio,
        clock ?? DateTime.now,
      ),
    );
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

  /// Conditional `GET` (`If-None-Match`). Returns [ConditionalResponse] with
  /// `notModified` set on a 304 (no body), else the body and its `ETag`.
  Future<ConditionalResponse> getConditional(
    String path, {
    String? etag,
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await dio.get<Object?>(
        path,
        queryParameters: query,
        options: Options(
          headers: {'If-None-Match': ?etag},
          validateStatus: (s) =>
              s != null && ((s >= 200 && s < 300) || s == 304),
        ),
      );
      if (res.statusCode == 304) {
        return ConditionalResponse(notModified: true, etag: etag);
      }
      return ConditionalResponse(
        notModified: false,
        body: res.data,
        etag: res.headers.value('etag'),
      );
    } on DioException catch (e) {
      throw mapDioException(e);
    }
  }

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

/// Result of [ApiClient.getConditional].
class ConditionalResponse {
  const ConditionalResponse({required this.notModified, this.body, this.etag});

  /// The server answered 304: reuse what you have.
  final bool notModified;
  final Object? body;

  /// Validator to send back as `If-None-Match` next time.
  final String? etag;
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

/// Path of the token rotation endpoint (`POST`, last 60 minutes of life).
const tokenRefreshPath = '/api/token/refresh';

/// Refresh once less than this is left. The server only accepts a refresh in
/// the last 60 minutes; asking at 50 leaves slack for clock skew.
const tokenRefreshWindow = Duration(minutes: 50);

const _noRefresh = 'noRefresh';
const _sentToken = 'sentToken';
const _retried = 'retried';

/// Adds the bearer token and keeps it alive (#11): refreshes before it
/// expires and once on a 401. One in-flight refresh is shared by all
/// concurrent requests, because the server revokes the old token on success
/// and answers 401 to a second refresh with it.
class _AuthInterceptor extends Interceptor {
  _AuthInterceptor(this._store, this._unauthorized, this._dio, this._clock);

  final TokenStore _store;
  final StreamController<void> _unauthorized;
  final Dio _dio;
  final DateTime Function() _clock;
  Future<String?>? _inflight;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[_noRefresh] != true) await _refreshIfDue();
    final token = await _store.read();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
      options.extra[_sentToken] = token;
    }
    handler.next(options);
  }

  Future<void> _refreshIfDue() async {
    final expiry = await _store.readExpiry();
    if (expiry == null) return;
    final left = expiry.difference(_clock().toUtc());
    if (left > tokenRefreshWindow || left <= Duration.zero) return;
    await _refresh();
  }

  /// Rotates the token; returns the new one, or `null` when it did not work
  /// (too early, offline, rejected). Never throws.
  Future<String?> _refresh() =>
      _inflight ??= _doRefresh().whenComplete(() => _inflight = null);

  Future<String?> _doRefresh() async {
    try {
      final res = await _dio.post<Object?>(
        tokenRefreshPath,
        options: Options(extra: {_noRefresh: true}),
      );
      final body = res.data;
      final token = body is Map ? body['token'] : null;
      if (token is! String || token.isEmpty) return null;
      var expiresAt = DateTime.tryParse('${(body! as Map)['expires_at']}');
      final secs = (body as Map)['expires_in'];
      if (expiresAt == null && secs is int) {
        expiresAt = _clock().add(Duration(seconds: secs));
      }
      await _store.write(token, expiresAt: expiresAt?.toUtc());
      return token;
    } on DioException {
      // 400 (too early), offline or 401: the caller decides what to do.
      return null;
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final req = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        req.extra[_noRefresh] == true ||
        req.extra[_retried] == true ||
        req.path == '/api/login') {
      _notify(err);
      return handler.next(err);
    }
    final fresh = await _freshToken(req.extra[_sentToken] as String?);
    if (fresh == null) {
      _notify(err);
      return handler.next(err);
    }
    req.extra[_retried] = true;
    if (req.data is FormData) req.data = (req.data as FormData).clone();
    try {
      handler.resolve(await _dio.fetch<Object?>(req));
    } on DioException catch (e) {
      handler.reject(e);
    }
  }

  /// A token newer than the one that failed: either another request already
  /// rotated it, or a refresh now succeeds. `null` means the session is over.
  Future<String?> _freshToken(String? sent) async {
    final current = await _store.read();
    if (current != null && current.isNotEmpty && current != sent) {
      return current;
    }
    final expiry = await _store.readExpiry();
    if (expiry == null || !expiry.isAfter(_clock().toUtc())) return null;
    return _refresh();
  }

  void _notify(DioException err) {
    if (err.response?.statusCode == 401 && !_unauthorized.isClosed) {
      _unauthorized.add(null);
    }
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
