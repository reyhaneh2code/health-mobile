import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/shell/offline_banner.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/test_container.dart';

void main() {
  test('age text in Persian', () {
    final now = DateTime.utc(2026, 12, 9, 12);
    expect(syncAgeText(now, now), 'لحظاتی پیش');
    expect(
      syncAgeText(now.subtract(const Duration(minutes: 7)), now),
      '۷ دقیقه پیش',
    );
    expect(
      syncAgeText(now.subtract(const Duration(hours: 3)), now),
      '۳ ساعت پیش',
    );
    expect(
      syncAgeText(now.subtract(const Duration(days: 2)), now),
      '۲ روز پیش',
    );
  });

  testWidgets('banner shows only while served from cache', (tester) async {
    final c = makeContainer(addTearDown: addTearDown);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const Directionality(
          textDirection: TextDirection.rtl,
          child: MaterialApp(home: Scaffold(body: OfflineBanner())),
        ),
      ),
    );
    expect(find.textContaining('بدون اتصال'), findsNothing);
    c
        .read(offlineSinceProvider.notifier)
        .set(DateTime.now().subtract(const Duration(minutes: 5)));
    await tester.pump();
    expect(
      find.textContaining('بدون اتصال، داده‌های ۵ دقیقه پیش'),
      findsOneWidget,
    );
    c.read(offlineSinceProvider.notifier).set(null);
    await tester.pump();
    expect(find.textContaining('بدون اتصال'), findsNothing);
  });
}
