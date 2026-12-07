import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/profile/profile_page.dart';
import 'package:hdashboard/features/profile/theme_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

void main() {
  test('parseThemeMode falls back to system', () {
    expect(parseThemeMode('dark'), ThemeMode.dark);
    expect(parseThemeMode('light'), ThemeMode.light);
    expect(parseThemeMode(null), ThemeMode.system);
    expect(parseThemeMode('x'), ThemeMode.system);
  });

  test('UserProfile reads id and n_code', () {
    final u = UserProfile.fromJson({'id': 7, 'n_code': '123'});
    expect(u.id, 7);
    expect(u.nCode, '123');
  });

  testWidgets('shows user, server, version and switches theme', (tester) async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {'id': 7, 'n_code': '0012345678'});
    final store = MemoryTokenStore('t');
    final themeStore = MemoryThemeModeStore();
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(
          store: store,
          themeStore: themeStore,
          extra: [
            apiClientProvider.overrideWithValue(
              makeFakeClientWith(api, store).client,
            ),
          ],
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ProfilePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('کد ملی 0012345678'), findsOneWidget);
    expect(find.text('https://x.invalid'), findsOneWidget);
    expect(find.text('1.2.3+4'), findsOneWidget);

    await tester.tap(find.text('تیره'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(await themeStore.read(), 'dark');
  });
}
