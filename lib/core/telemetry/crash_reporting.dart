import 'dart:async';

import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/telemetry/sentry_scrubber.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Sentry environment shared by every mobile build; the app environment
/// (staging/prod) goes in the `app_env` tag.
const sentryEnvironment = 'mobile';

/// Crash reporting runs only in staging and prod, and only when a DSN was
/// compiled in. Everywhere else the app starts without Sentry at all.
bool crashReportingEnabled(AppConfig config) =>
    config.hasSentry && config.env != AppEnv.dev;

/// Runs [appRunner], with Sentry wrapped around it when enabled.
///
/// Failures to initialise (for example no route to Sentry from an internal
/// network) never block startup: events are queued/dropped silently.
Future<void> runWithCrashReporting(
  AppConfig config,
  FutureOr<void> Function() appRunner,
) async {
  if (!crashReportingEnabled(config)) {
    await appRunner();
    return;
  }
  try {
    await SentryFlutter.init((o) {
      o
        ..dsn = config.sentryDsn
        ..environment = sentryEnvironment
        ..sendDefaultPii = false
        ..attachScreenshot = false
        ..attachViewHierarchy = false
        ..maxBreadcrumbs = 0
        ..tracesSampleRate = 0
        ..beforeBreadcrumb = dropBreadcrumb
        ..beforeSend = (event, hint) => scrubEvent(event);
    }, appRunner: appRunner);
  } on Object {
    // Reporting must be harmless when it cannot start.
    await appRunner();
  }
}
