import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:integration_test/integration_test.dart';

/// Skeleton for #33: run with `flutter test integration_test`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app launches', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: App(
          config: AppConfig(
            env: AppEnv.staging,
            apiBaseUrl: 'https://x.invalid',
            sentryDsn: '',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(App), findsOneWidget);
  });
}
