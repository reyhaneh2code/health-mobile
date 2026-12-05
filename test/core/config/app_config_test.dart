import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/config/app_config.dart';

void main() {
  test('AppEnv.parse maps names and falls back to dev', () {
    expect(AppEnv.parse('prod'), AppEnv.prod);
    expect(AppEnv.parse('staging'), AppEnv.staging);
    expect(AppEnv.parse('nope'), AppEnv.dev);
  });

  test('fromEnvironment defaults to dev without defines', () {
    final c = AppConfig.fromEnvironment();
    expect(c.env, AppEnv.dev);
    expect(c.isProd, isFalse);
    expect(c.hasSentry, isFalse);
  });
}
