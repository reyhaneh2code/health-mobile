import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/tickets/new_ticket_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _unitsPage() => {
  'data': [
    {
      'id': 3,
      'name': 'مرکز بهداشت',
      'is_active': true,
      'can_receive_tickets': true,
    },
    {
      'id': 4,
      'name': 'غیرفعال',
      'is_active': false,
      'can_receive_tickets': true,
    },
    {
      'id': 5,
      'name': 'بدون تیکت',
      'is_active': true,
      'can_receive_tickets': false,
    },
  ],
  'meta': {'current_page': 1, 'last_page': 1, 'total': 3},
};

void main() {
  test('validators mirror server limits', () {
    expect(NewTicketValidators.subject(' '), isNotNull);
    expect(NewTicketValidators.subject('a' * 256), isNotNull);
    expect(NewTicketValidators.subject('ok'), isNull);
    expect(NewTicketValidators.content(''), isNotNull);
    expect(NewTicketValidators.content('a' * 20001), isNotNull);
    expect(NewTicketValidators.unitId('۱۲'), isNull);
    expect(NewTicketValidators.unitId('x'), isNotNull);
  });

  test('targetUnits prefers target-units endpoint', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/tickets/target-units', body: _unitsPage());
    final u = await TicketRepository(f.client).targetUnits();
    expect(u.map((e) => e.id), [3]);
  });

  test('targetUnits reads the real unpaginated {data} shape', () async {
    final f = makeFakeClient();
    f.api.on(
      'GET',
      '/api/tickets/target-units',
      body: {
        'data': [
          {'id': 3, 'name': 'مرکز بهداشت'},
          {'id': 5, 'name': 'فناوری'},
        ],
      },
    );
    final u = await TicketRepository(f.client).targetUnits();
    expect(u.map((e) => e.id), [3, 5]);
  });

  test('meta maps server labels and falls back when the call fails', () async {
    final f = makeFakeClient();
    f.api.on(
      'GET',
      '/api/tickets/meta',
      body: {
        'priorities': [
          {'value': 'urgent', 'label': 'خیلی فوری'},
        ],
        'statuses': [
          {'value': 'created', 'label': 'جدید'},
        ],
      },
    );
    final m = await TicketRepository(f.client).meta();
    expect(m.priorityLabel(TicketPriority.urgent), 'خیلی فوری');
    expect(m.priorityLabel(TicketPriority.low), TicketPriority.low.label);
    expect(m.statuses['created'], 'جدید');

    final g = makeFakeClient();
    g.api.on('GET', '/api/tickets/meta', status: 404, body: {'message': 'x'});
    final empty = await TicketRepository(g.client).meta();
    expect(empty.priorities, isEmpty);
  });

  test('targetUnits falls back to /api/units and filters', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/units', body: _unitsPage());
    final u = await TicketRepository(f.client).targetUnits();
    expect(u.single.name, 'مرکز بهداشت');
  });

  test('targetUnits rethrows the first failure when both fail', () async {
    final f = makeFakeClient();
    f.api.on(
      'GET',
      '/api/tickets/target-units',
      status: 403,
      body: {'message': 'x'},
    );
    f.api.on('GET', '/api/units', status: 403, body: {'message': 'y'});
    await expectLater(
      TicketRepository(f.client).targetUnits(),
      throwsA(isA<Object>()),
    );
  });

  testWidgets('submits, shows 422 under fields, then navigates', (
    tester,
  ) async {
    final api = FakeApi()
      ..on('GET', '/api/tickets/target-units', body: _unitsPage())
      ..on(
        'POST',
        '/api/tickets',
        status: 422,
        body: {
          'message': 'bad',
          'errors': {
            'subject': ['موضوع تکراری است'],
          },
        },
      );
    final store = MemoryTokenStore('t');
    final c = ProviderContainer(
      overrides: [
        ...testOverrides(store: store),
        apiClientProvider.overrideWithValue(
          makeFakeClientWith(api, store).client,
        ),
      ],
    );
    addTearDown(c.dispose);
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(path: '/new', builder: (_, _) => const NewTicketPage()),
        GoRoute(path: '/tickets', builder: (_, _) => const Scaffold()),
        GoRoute(
          path: '/tickets/:id',
          builder: (_, s) => Text('detail ${s.pathParameters['id']}'),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('ثبت تیکت'));
    await tester.pumpAndSettle();
    expect(find.text('موضوع را وارد کنید.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'سلام');
    await tester.enterText(find.byType(TextFormField).at(1), 'شرح');
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مرکز بهداشت').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('ثبت تیکت'));
    await tester.tap(find.text('ثبت تیکت'));
    await tester.pumpAndSettle();
    expect(find.text('موضوع تکراری است'), findsOneWidget);

    api.on(
      'POST',
      '/api/tickets',
      status: 201,
      body: {
        'success': true,
        'data': {
          'id': 77,
          'ticket_code': 'T-1',
          'subject': 'سلام',
          'content': 'شرح',
          'priority': 'normal',
          'status': 'created',
          'user_id': 1,
          'unit_id': 3,
        },
      },
    );
    await tester.tap(find.text('ثبت تیکت'));
    await tester.pumpAndSettle();
    expect(find.text('detail 77'), findsOneWidget);
    final post = api.requests.where((r) => r.method == 'POST').last;
    expect(post.path, '/api/tickets');
  });
}
