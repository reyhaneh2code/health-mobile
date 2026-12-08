import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/features/update/app_version.dart';
import 'package:hdashboard/features/update/update_checker.dart';

void main() {
  group('AppVersion', () {
    test('parses tags and build metadata', () {
      expect(AppVersion.tryParse('v1.2.3'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('1.2.3+7'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('1.2.3-rc1'), const AppVersion(1, 2, 3));
      expect(AppVersion.tryParse('abc'), isNull);
      expect(AppVersion.tryParse('1.2'), isNull);
    });

    test('compares numerically', () {
      expect(const AppVersion(1, 10, 0) > const AppVersion(1, 9, 9), isTrue);
      expect(const AppVersion(2, 0, 0) > const AppVersion(1, 99, 99), isTrue);
      expect(const AppVersion(1, 0, 0) > const AppVersion(1, 0, 0), isFalse);
    });
  });

  group('UpdateChecker.parse', () {
    const installed = AppVersion(1, 0, 0);
    Map<String, Object?> release({
      String tag = 'v1.1.0',
      bool prerelease = false,
      List<Object?> assets = const [],
    }) => {
      'tag_name': tag,
      'html_url': 'https://github.com/x/y/releases/tag/$tag',
      'body': 'notes',
      'prerelease': prerelease,
      'draft': false,
      'assets': assets,
    };

    test('newer release prefers the APK asset link', () {
      final info = UpdateChecker.parse(
        release(
          assets: [
            {'name': 'a.aab', 'browser_download_url': 'https://d/a.aab'},
            {'name': 'a.apk', 'browser_download_url': 'https://d/a.apk'},
          ],
        ),
        installed,
      );
      expect(info?.version, const AppVersion(1, 1, 0));
      expect(info?.downloadUrl, 'https://d/a.apk');
    });

    test('falls back to the release page without an APK', () {
      final info = UpdateChecker.parse(release(), installed);
      expect(info?.downloadUrl, contains('/releases/tag/v1.1.0'));
    });

    test('same, older, pre-release or malformed give null', () {
      expect(UpdateChecker.parse(release(tag: 'v1.0.0'), installed), isNull);
      expect(UpdateChecker.parse(release(tag: 'v0.9.0'), installed), isNull);
      expect(
        UpdateChecker.parse(release(prerelease: true), installed),
        isNull,
      );
      expect(UpdateChecker.parse(release(tag: 'nightly'), installed), isNull);
      expect(UpdateChecker.parse('oops', installed), isNull);
    });
  });
}
