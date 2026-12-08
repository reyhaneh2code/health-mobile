import 'package:sentry_flutter/sentry_flutter.dart';

const _redacted = '[redacted]';

final _patterns = <RegExp>[
  // Authorization header values.
  RegExp(r'Bearer\s+\S+', caseSensitive: false),
  // Sanctum plain-text tokens: "<id>|<40 chars>".
  RegExp(r'\b\d+\|[A-Za-z0-9]{20,}\b'),
  // Iranian national code: 10 digits (Latin, Persian or Arabic-Indic).
  RegExp('(?<![0-9۰-۹٠-٩])[0-9۰-۹٠-٩]{10}(?![0-9۰-۹٠-٩])'),
];

/// Replaces tokens and national codes inside [input].
String scrubText(String input) {
  var out = input;
  for (final p in _patterns) {
    out = out.replaceAll(p, _redacted);
  }
  return out;
}

/// Removes everything that could carry personal data from [event]; the
/// stack trace and device info stay. Wired as Sentry's `beforeSend`.
SentryEvent scrubEvent(SentryEvent event) {
  event
    // No request (headers, body, cookies, URL query) and no user at all.
    ..request = null
    ..user = null
    // Free-form extras and breadcrumbs may hold ticket text or tokens.
    // Deprecated in the SDK, still sent by some integrations.
    // ignore: deprecated_member_use
    ..extra = null
    ..breadcrumbs = null;
  final message = event.message;
  if (message != null) {
    event.message = SentryMessage(
      scrubText(message.formatted),
      template: message.template == null ? null : scrubText(message.template!),
    );
  }
  for (final e in event.exceptions ?? const <SentryException>[]) {
    final v = e.value;
    if (v != null) e.value = scrubText(v);
  }
  final tx = event.transaction;
  if (tx != null) event.transaction = scrubText(tx);
  return event;
}

/// `beforeBreadcrumb`: breadcrumbs are never kept.
Breadcrumb? dropBreadcrumb(Breadcrumb? crumb, Hint hint) => null;
