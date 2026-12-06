import 'package:dio/dio.dart';

/// Result of probing a server address.
enum ConnectionResult {
  /// Laravel health route `/up` answered 200.
  ok,

  /// `/up` missing but `/api/user` answered 401: h-dashboard is reachable.
  reachableViaApi,

  /// Something answered but it does not look like h-dashboard.
  notHDashboard,

  /// No answer (DNS, refused, timeout).
  unreachable;

  bool get isSuccess => this == ok || this == reachableViaApi;

  String get message => switch (this) {
    ok => 'اتصال به سرور برقرار است.',
    reachableViaApi => 'سرور در دسترس است.',
    notHDashboard => 'این آدرس سرور داشبورد سلامت به نظر نمی‌رسد.',
    unreachable => 'اتصال به سرور برقرار نشد. آدرس و شبکه را بررسی کنید.',
  };
}

/// Probes `GET /up`, falling back to `GET /api/user` (401 means reachable).
///
/// Uses its own [Dio] so no token is ever sent to an unverified address.
Future<ConnectionResult> checkConnection(String baseUrl, {Dio? dio}) async {
  final client = dio ?? Dio();
  client.options
    ..baseUrl = baseUrl
    ..connectTimeout = const Duration(seconds: 6)
    ..receiveTimeout = const Duration(seconds: 6)
    ..headers['Accept'] = 'application/json'
    ..validateStatus = (_) => true;
  try {
    final up = await client.get<Object?>('/up');
    if (up.statusCode == 200) return ConnectionResult.ok;
    final user = await client.get<Object?>('/api/user');
    if (user.statusCode == 401) return ConnectionResult.reachableViaApi;
    return ConnectionResult.notHDashboard;
  } on DioException {
    return ConnectionResult.unreachable;
  }
}
