import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/tickets/tickets_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _t(
  int id, {
  String status = 'created',
  String priority = 'normal',
  String? deadline,
}) => {
  'id': id,
  'ticket_code': 'TK-$id',
  'subject': 'موضوع $id',
  'priority': priority,
  'status': status,
  'status_name': status,
  'user_id': 7,
  'unit_id': 3,
  'deadline': deadline,
  'created_at': DateTime.now().toUtc().toIso8601String(),
  'unit': {'id': 3, 'name': 'مرکز بهداشت'},
};

Map<String, dynamic> _page(List<Map<String, dynamic>> items) => {
  'data': items,
  'meta': {'current_page': 1, 'last_page': 1, 'total': items.length},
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

Widget _app(ProviderContainer c) => UncontrolledProviderScope(
  container: c,
  child: const MaterialApp(home: TicketsPage()),
);

void main() {
  FakeApi api() => FakeApi()
    ..on(
      'GET',
      '/api/tickets',
      body: _page([
        _t(1, priority: 'urgent', deadline: '2030-01-01T10:00:00Z'),
        _t(2, status: 'accepted'),
        _t(3, status: 'completed', priority: 'low'),
      ]),
    );

  testWidgets('default tab asks for assigned_to_me and renders the card', (
    tester,
  ) async {
    final fake = api();
    final c = _container(fake);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    expect(
      fake.requests
          .firstWhere((r) => r.path == '/api/tickets')
          .query['assigned_to_me'],
      1,
    );
    expect(find.text('TK-1'), findsOneWidget);
    expect(find.text('موضوع 1'), findsOneWidget);
    expect(find.text('فوری'), findsOneWidget);
    expect(find.byKey(const ValueKey('deadline')), findsOneWidget);
    expect(find.text('مرکز بهداشت'), findsNWidgets(3));
  });

  testWidgets('tabs split open and closed tickets', (tester) async {
    final fake = api();
    final c = _container(fake);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('tab-closed')));
    await tester.pumpAndSettle();
    expect(find.text('TK-3'), findsOneWidget);
    expect(find.text('TK-1'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('tab-open')));
    await tester.pumpAndSettle();
    expect(find.text('TK-1'), findsOneWidget);
    expect(find.text('TK-2'), findsOneWidget);
    expect(find.text('TK-3'), findsNothing);
    // open/closed reuse the loaded pages and drop assigned_to_me for "all".
    expect(fake.requests.last.query['assigned_to_me'], isNull);

    await tester.tap(find.byKey(const ValueKey('tab-all')));
    await tester.pumpAndSettle();
    expect(find.text('TK-3'), findsOneWidget);
  });

  testWidgets('priority filter is sent to the server', (tester) async {
    final fake = api();
    final c = _container(fake);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('filter-priority')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فوری').last);
    await tester.pumpAndSettle();
    expect(
      fake.requests
          .where((r) => r.path == '/api/tickets')
          .last
          .query['priority'],
      'urgent',
    );
  });

  testWidgets('search text and unit filter are sent to the server', (
    tester,
  ) async {
    final fake = api()
      ..on(
        'GET',
        '/api/tickets/target-units',
        body: {
          'data': [
            {'id': 3, 'name': 'شبکه الف'},
            {'id': 4, 'name': 'شبکه ب'},
          ],
        },
      );
    final c = _container(fake);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('ticket-search')), 'TK-2');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    final last = fake.requests.where((r) => r.path == '/api/tickets').last;
    expect(last.query['search'], 'TK-2');

    await tester.tap(find.byKey(const ValueKey('filter-unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شبکه ب').last);
    await tester.pumpAndSettle();
    final q = fake.requests.where((r) => r.path == '/api/tickets').last.query;
    expect(q['unit_id'], 4);
    expect(q['search'], 'TK-2');
  });

  testWidgets('empty state', (tester) async {
    final fake = FakeApi()..on('GET', '/api/tickets', body: _page([]));
    final c = _container(fake);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    expect(find.text('تیکتی وجود ندارد.'), findsOneWidget);
  });
}
