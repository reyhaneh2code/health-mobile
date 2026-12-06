import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const config = AppConfig(
    env: AppEnv.staging,
    apiBaseUrl: 'https://x.invalid',
    sentryDsn: '',
  );

  testWidgets('App is RTL with Vazirmatn font', (tester) async {
    await tester.pumpWidget(const App(config: config));
    expect(find.textContaining('staging'), findsOneWidget);
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Directionality.of(ctx), TextDirection.rtl);
    expect(Localizations.localeOf(ctx).languageCode, 'fa');
    expect(Theme.of(ctx).textTheme.bodyMedium?.fontFamily, 'Vazirmatn');
  });

  testWidgets('sample page renders in dark theme', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const App(config: config));
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(ctx).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
