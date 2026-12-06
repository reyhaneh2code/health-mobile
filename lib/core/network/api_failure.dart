/// Category of a failed API call.
enum ApiFailureKind {
  /// 401: token missing, expired or revoked.
  unauthorized,

  /// 403: the user lacks the ability or permission.
  forbidden,

  /// 404.
  notFound,

  /// 422: Laravel validation errors.
  validation,

  /// 429: rate limited.
  rateLimited,

  /// Connection failure or timeout.
  network,

  /// 5xx or any other unexpected response.
  server,
}

/// A single error type for every failed API call.
class ApiFailure implements Exception {
  const ApiFailure({
    required this.kind,
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
    this.retryAfter,
    this.requestId,
    this.serverMessage,
  });

  final ApiFailureKind kind;

  /// Persian message that is safe to show to the user.
  final String message;
  final int? statusCode;

  /// Laravel `errors` map: field name to its messages (422).
  final Map<String, List<String>> fieldErrors;

  /// Parsed `Retry-After` header (429).
  final Duration? retryAfter;

  /// `X-Request-Id` of the response, for troubleshooting.
  final String? requestId;

  /// Raw server `message`, such as `Unit not accessible.` (403).
  final String? serverMessage;

  /// First message of [field], if any.
  String? fieldError(String field) {
    final list = fieldErrors[field];
    return (list == null || list.isEmpty) ? null : list.first;
  }

  @override
  String toString() => 'ApiFailure($kind, $statusCode, $message)';
}
