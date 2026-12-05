import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';

void main() {
  testWidgets('App shows the environment name', (tester) async {
    await tester.pumpWidget(
      const App(
        config: AppConfig(
          env: AppEnv.staging,
          apiBaseUrl: 'https://x.invalid',
          sentryDsn: '',
        ),
      ),
    );
    expect(find.text('staging'), findsOneWidget);
  });
}
