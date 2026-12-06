import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const config = AppConfig(
    env: AppEnv.staging,
    apiBaseUrl: 'https://x.invalid',
    sentryDsn: '',
  );

  Widget app({String? token}) => ProviderScope(
    overrides: [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore(token)),
      initialServerUrlProvider.overrideWithValue('https://x.invalid'),
    ],
    child: const App(config: config),
  );

  testWidgets('App is RTL with Vazirmatn font', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Directionality.of(ctx), TextDirection.rtl);
    expect(Localizations.localeOf(ctx).languageCode, 'fa');
    expect(Theme.of(ctx).textTheme.bodyMedium?.fontFamily, 'Vazirmatn');
  });

  testWidgets('renders in dark theme', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(app(token: 't'));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Theme.of(ctx).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
