import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final url = await loadServerUrl(SecureServerUrlStore(), config.apiBaseUrl);
  runApp(
    ProviderScope(
      overrides: [initialServerUrlProvider.overrideWithValue(url)],
      child: App(config: config),
    ),
  );
}
