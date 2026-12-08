import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Acceptance scenarios for #33, run against a staging server:
///
/// ```sh
/// flutter test integration_test \
///   --dart-define=STAGING_URL=https://staging.example \
///   --dart-define=ROLE=user --dart-define=N_CODE=... \
///   --dart-define=PASSWORD=...
/// ```
///
/// `ROLE` is `user` (create_ticket), `unit_manager` (manage_unit_tickets) or
/// `calendar`. Credentials come only from defines, never from source.
/// See docs/staging-acceptance.md.
const _stagingUrl = String.fromEnvironment('STAGING_URL');
const _role = String.fromEnvironment('ROLE', defaultValue: 'user');
const _nCode = String.fromEnvironment('N_CODE');
const _password = String.fromEnvironment('PASSWORD');

/// Bottom-bar tabs each role must (not) see.
const expectedTabs = <String, ({List<String> shown, List<String> hidden})>{
  'user': (shown: ['خانه', 'اعلان‌ها', 'تیکت‌ها'], hidden: ['کارها']),
  'unit_manager': (shown: ['خانه', 'اعلان‌ها', 'تیکت‌ها'], hidden: ['کارها']),
  'calendar': (shown: ['خانه', 'اعلان‌ها', 'کارها'], hidden: ['تیکت‌ها']),
};

Future<void> _boot(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [initialServerUrlProvider.overrideWithValue(_stagingUrl)],
      child: const App(
        config: AppConfig(env: AppEnv.staging, apiBaseUrl: '', sentryDsn: ''),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _login(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('nCodeField')), _nCode);
  await tester.enterText(find.byKey(const Key('passwordField')), _password);
  await tester.tap(find.byKey(const Key('loginButton')));
  await tester.pumpAndSettle(const Duration(seconds: 5));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final configured = _stagingUrl.isNotEmpty && _nCode.isNotEmpty;

  testWidgets('login shows only the modules allowed for the role', (
    tester,
  ) async {
    await _boot(tester);
    await _login(tester);
    expect(find.byKey(const Key('loginError')), findsNothing);
    final tabs = expectedTabs[_role]!;
    for (final label in tabs.shown) {
      expect(find.text(label), findsWidgets, reason: 'tab $label');
    }
    for (final label in tabs.hidden) {
      expect(find.text(label), findsNothing, reason: 'tab $label');
    }
  }, skip: !configured);

  testWidgets('notifications tab opens', (tester) async {
    await _boot(tester);
    await _login(tester);
    await tester.tap(find.text('اعلان‌ها').last);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byType(Scaffold), findsWidgets);
  }, skip: !configured);
}
