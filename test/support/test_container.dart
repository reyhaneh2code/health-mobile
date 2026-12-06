import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';

const testConfig = AppConfig(
  env: AppEnv.staging,
  apiBaseUrl: 'https://x.invalid',
  sentryDsn: '',
);

/// Standard overrides: in-memory token store, fake server URL, optional
/// fake store.
List<Override> testOverrides({
  String? token,
  MemoryTokenStore? store,
  List<Override> extra = const [],
}) => [
  tokenStoreProvider.overrideWithValue(
    store ?? MemoryTokenStore(token),
  ),
  initialServerUrlProvider.overrideWithValue('https://x.invalid'),
  ...extra,
];

/// A [ProviderContainer] that is disposed when the test ends.
/// Pass addTearDown from the test body.
ProviderContainer makeContainer({
  required void Function(void Function()) addTearDown,
  String? token,
  List<Override> overrides = const [],
}) {
  final c = ProviderContainer(
    overrides: [
      ...testOverrides(token: token),
      ...overrides,
    ],
  );
  addTearDown(c.dispose);
  return c;
}
