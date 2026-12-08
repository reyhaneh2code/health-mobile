import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/todos/todo_repository.dart';
import 'package:hdashboard/features/todos/todos_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _todo(
  int id,
  String start, {
  bool done = false,
  String? end,
}) => {
  'id': id,
  'title': 'کار $id',
  'start_at': start,
  'end_at': end,
  'is_completed': done,
  'unit': {'id': 3, 'name': 'مرکز بهداشت'},
};

Map<String, dynamic> _page(List<Map<String, dynamic>> d) => {
  'data': d,
  'meta': {'current_page': 1, 'last_page': 1, 'total': d.length},
};

ProviderContainer _container(FakeApi api) {
  final store = MemoryTokenStore('t');
  return ProviderContainer(
    overrides: [
      ...testOverrides(store: store),
      apiClientProvider.overrideWithValue(
        makeFakeClientWith(api, store).client,
      ),
    ],
  );
}

void main() {
  test('jalaliMonthRange spans two Gregorian months', () {
    final r = jalaliMonthRange(1405, 9); // آذر ۱۴۰۵
    expect(r.start, DateTime(2026, 11, 22));
    expect(r.end, DateTime(2026, 12, 21));
  });

  test('forJalaliMonth merges two requests and filters outside days', () async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/todos',
        body: _page([
          _todo(1, DateTime(2026, 11, 25, 9).toIso8601String()),
          _todo(2, DateTime(2026, 11, 10, 9).toIso8601String()),
          _todo(3, DateTime(2026, 12, 21, 9).toIso8601String()),
          _todo(4, DateTime(2026, 12, 25, 9).toIso8601String()),
        ]),
      );
    final c = _container(api);
    addTearDown(c.dispose);
    final todos = await c.read(todoRepositoryProvider).forJalaliMonth(1405, 9);
    expect(todos.map((t) => t.id), [1, 3]);
    final months = api.requests.map((r) => r.query['month']).toSet();
    expect(months, {11, 12});
  });

  testWidgets('day view shows todos, time, unit and status', (tester) async {
    final now = DateTime.now();
    final api = FakeApi()
      ..on(
        'GET',
        '/api/todos',
        body: _page([
          _todo(
            1,
            DateTime(now.year, now.month, now.day, 8, 30).toIso8601String(),
            end: DateTime(now.year, now.month, now.day, 10).toIso8601String(),
          ),
          _todo(
            2,
            DateTime(now.year, now.month, now.day, 11).toIso8601String(),
            done: true,
          ),
        ]),
      );
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: TodosPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('کار 1'), findsOneWidget);
    expect(find.textContaining('۰۸:۳۰ تا ۱۰:۰۰'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(api.requests.first.query['date'], isNotNull);

    await tester.tap(find.text('ماه'));
    await tester.pumpAndSettle();
    expect(api.requests.last.query['month'], isNotNull);
    expect(find.textContaining('کار'), findsWidgets);
  });

  testWidgets('empty day shows the empty state', (tester) async {
    final api = FakeApi()..on('GET', '/api/todos', body: _page([]));
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: TodosPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('کاری برای این روز ثبت نشده.'), findsOneWidget);
  });
}
