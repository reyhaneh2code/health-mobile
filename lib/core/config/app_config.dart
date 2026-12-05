/// Deployment environments, selected with `--dart-define-from-file=env/<env>.json`.
enum AppEnv {
  dev,
  staging,
  prod;

  static AppEnv parse(String value) => AppEnv.values.firstWhere(
    (e) => e.name == value,
    orElse: () => AppEnv.dev,
  );
}

/// Build-time configuration read from `--dart-define` values.
class AppConfig {
  const AppConfig({
    required this.env,
    required this.apiBaseUrl,
    required this.sentryDsn,
  });

  /// Reads the compile-time defines (see `env/*.json`).
  factory AppConfig.fromEnvironment() => AppConfig(
    env: AppEnv.parse(const String.fromEnvironment('ENV', defaultValue: 'dev')),
    apiBaseUrl: const String.fromEnvironment('API_BASE_URL'),
    sentryDsn: const String.fromEnvironment('SENTRY_DSN'),
  );

  final AppEnv env;
  final String apiBaseUrl;
  final String sentryDsn;

  bool get isProd => env == AppEnv.prod;
  bool get hasSentry => sentryDsn.isNotEmpty;
}
