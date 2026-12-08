import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/core/telemetry/crash_reporting.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:hdashboard/features/tickets/attachment_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final url = await loadServerUrl(SecureServerUrlStore(), config.apiBaseUrl);
  // Attachments are only ever kept in the temp folder; drop leftovers.
  try {
    await AttachmentService(
      ApiClient(baseUrl: url, tokenStore: SecureTokenStore()),
    ).clear();
  } on Object {
    // Best effort.
  }
  await runWithCrashReporting(
    config,
    () => runApp(
      ProviderScope(
        overrides: [initialServerUrlProvider.overrideWithValue(url)],
        child: App(config: config),
      ),
    ),
  );
}
