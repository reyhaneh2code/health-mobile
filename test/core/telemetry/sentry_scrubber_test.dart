import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/telemetry/crash_reporting.dart';
import 'package:hdashboard/core/telemetry/sentry_scrubber.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test(
    'scrubText removes bearer tokens, sanctum tokens and national codes',
    () {
      final out = scrubText(
        'Authorization: Bearer 12|abcdefghijklmnopqrstuvwxyz0123456789ABCD '
        'code 0012345678 and ۰۰۱۲۳۴۵۶۷۸ but 12345 stays',
      );
      expect(out, isNot(contains('abcdefghij')));
      expect(out, isNot(contains('0012345678')));
      expect(out, isNot(contains('۰۰۱۲۳۴۵۶۷۸')));
      expect(out, contains('12345 stays'));
    },
  );

  test('scrubEvent drops request, user, extras and breadcrumbs', () {
    final event = SentryEvent(
      request: SentryRequest(
        url: 'https://x/api/tickets',
        headers: {'Authorization': 'Bearer secret'},
        data: {'body': 'ticket text'},
      ),
      user: SentryUser(id: '1', username: '0012345678'),
      // Deprecated field; the scrubber must still clear it.
      // Deprecated field; the scrubber must still clear it.
      // ignore: deprecated_member_use
      extra: {'ticket': 'متن تیکت'},
      breadcrumbs: [Breadcrumb(message: 'tap')],
      message: SentryMessage('login 0012345678 failed'),
      exceptions: [
        SentryException(type: 'StateError', value: 'Bearer abc.def failed'),
      ],
    );
    final out = scrubEvent(event);
    expect(out.request, isNull);
    expect(out.user, isNull);
    // Deprecated field; the scrubber must still clear it.
    // ignore: deprecated_member_use
    expect(out.extra, isNull);
    expect(out.breadcrumbs, isNull);
    expect(out.message!.formatted, isNot(contains('0012345678')));
    expect(out.exceptions!.single.value, isNot(contains('abc.def')));
    expect(out.exceptions!.single.type, 'StateError');
  });

  test('dropBreadcrumb never keeps a breadcrumb', () {
    expect(dropBreadcrumb(Breadcrumb(message: 'x'), Hint()), isNull);
  });

  test('crash reporting only in staging/prod with a DSN', () {
    AppConfig c(AppEnv env, String dsn) =>
        AppConfig(env: env, apiBaseUrl: '', sentryDsn: dsn);
    expect(crashReportingEnabled(c(AppEnv.dev, 'https://k@o/1')), isFalse);
    expect(crashReportingEnabled(c(AppEnv.prod, '')), isFalse);
    expect(crashReportingEnabled(c(AppEnv.staging, 'https://k@o/1')), isTrue);
    expect(crashReportingEnabled(c(AppEnv.prod, 'https://k@o/1')), isTrue);
  });

  test('runWithCrashReporting just runs the app when disabled', () async {
    var ran = false;
    await runWithCrashReporting(
      const AppConfig(env: AppEnv.dev, apiBaseUrl: '', sentryDsn: ''),
      () => ran = true,
    );
    expect(ran, isTrue);
  });
}
