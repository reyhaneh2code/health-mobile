import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/home/home_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

void main() {
  testWidgets('logout button asks for confirmation then signs out', (
    tester,
  ) async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {})
      ..on('POST', '/api/logout', status: 204);
    final store = MemoryTokenStore('t');
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(store: store),
        apiClientProvider.overrideWithValue(
          makeFakeClientWith(api, store).client,
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(authControllerProvider);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomePage()),
      ),
    );

    await tester.tap(find.byIcon(Icons.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(container.read(authControllerProvider), AuthStatus.signedIn);

    await tester.tap(find.byIcon(Icons.logout));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خروج').last);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(container.read(authControllerProvider), AuthStatus.signedOut);
    expect(await store.read(), isNull);
  });
}
