// Sample *widget* test: the pattern every feature's main screen test follows
// (ProviderScope + testOverrides + App).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/test_container.dart';

void main() {
  testWidgets('signed-out app renders a screen', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: testOverrides(),
        child: const App(config: testConfig),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
