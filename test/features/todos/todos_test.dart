import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/todos/todo_repository.dart';
import 'package:hdashboard/features/todos/todo_validation.dart';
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

  test('forJalaliMonth asks once with from/to and keeps server rows', () async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/todos',
        body: _page([
          _todo(1, DateTime(2026, 11, 25, 9).toIso8601String()),
          _todo(3, DateTime(2026, 12, 21, 9).toIso8601String()),
        ]),
      );
    final c = _container(api);
    addTearDown(c.dispose);
    final todos = await c.read(todoRepositoryProvider).forJalaliMonth(1405, 9);
    expect(todos.map((t) => t.id), [1, 3]);
    final reqs = api.requests.where((r) => r.path == '/api/todos').toList();
    expect(reqs, hasLength(1));
    expect(reqs.single.query['from'], '2026-11-22');
    expect(reqs.single.query['to'], '2026-12-21');
    expect(reqs.single.query['month'], isNull);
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
    expect(api.requests.last.query['from'], isNotNull);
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

  test('TodoValidation mirrors server rules', () {
    expect(TodoValidation.title(''), isNotNull);
    expect(TodoValidation.title('ab'), isNotNull);
    expect(TodoValidation.title('abc'), isNull);
    expect(TodoValidation.title('a' * 256), isNotNull);
    final s = DateTime(2026, 12, 8, 10);
    expect(TodoValidation.start(null), isNotNull);
    expect(TodoValidation.end(s, null), isNull);
    expect(TodoValidation.end(s, s), isNull);
    expect(
      TodoValidation.end(s, s.subtract(const Duration(minutes: 1))),
      isNotNull,
    );
  });

  test('create, update and delete hit the right endpoints', () async {
    final api = FakeApi()
      ..on(
        'POST',
        '/api/todos',
        status: 201,
        body: {
          'success': true,
          'data': _todo(7, DateTime(2026, 12, 8, 9).toIso8601String()),
        },
      )
      ..on(
        'PUT',
        '/api/todos/7',
        body: {
          'success': true,
          'data': _todo(
            7,
            DateTime(2026, 12, 8, 9).toIso8601String(),
            done: true,
          ),
        },
      )
      ..on('DELETE', '/api/todos/7', body: {'success': true});
    final c = _container(api);
    addTearDown(c.dispose);
    final repo = c.read(todoRepositoryProvider);
    final start = DateTime(2026, 12, 8, 9);
    final created = await repo.create(title: '  کار جدید ', start: start);
    expect(created.id, 7);
    final post = api.requests.last.data! as Map;
    expect(post['title'], 'کار جدید');
    expect(post['start_at'], start.toUtc().toIso8601String());
    expect(post['end_at'], isNull);
    expect(post.containsKey('unit_id'), isFalse);

    final updated = await repo.update(
      7,
      title: 'کار جدید',
      start: start,
      isCompleted: true,
    );
    expect(updated.isCompleted, isTrue);
    expect((api.requests.last.data! as Map)['is_completed'], true);

    await repo.delete(7);
    expect(api.requests.last.method, 'DELETE');
  });

  test('server 422 surfaces field errors', () async {
    final api = FakeApi()
      ..on(
        'POST',
        '/api/todos',
        status: 422,
        body: {
          'message': 'invalid',
          'errors': {
            'end_at': ['bad'],
          },
        },
      );
    final c = _container(api);
    addTearDown(c.dispose);
    await expectLater(
      c
          .read(todoRepositoryProvider)
          .create(title: 'abc', start: DateTime(2026, 12, 8)),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.fieldError('end_at'),
          'end_at',
          'bad',
        ),
      ),
    );
  });

  testWidgets('add form validates then saves', (tester) async {
    final api = FakeApi()
      ..on('GET', '/api/todos', body: _page([]))
      ..on(
        'POST',
        '/api/todos',
        status: 201,
        body: {
          'success': true,
          'data': _todo(9, DateTime(2026, 12, 8, 9).toIso8601String()),
        },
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
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('افزودن'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان را وارد کنید.'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST'), isEmpty);

    await tester.enterText(find.byType(TextFormField), 'جلسه هفتگی');
    await tester.tap(find.text('افزودن'));
    await tester.pumpAndSettle();
    expect(api.requests.where((r) => r.method == 'POST'), hasLength(1));
    expect(find.text('کار جدید'), findsNothing);
  });

  testWidgets('swipe delete confirms, supports undo and deletes', (
    tester,
  ) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day, 8).toIso8601String();
    final api = FakeApi()
      ..on('GET', '/api/todos', body: _page([_todo(1, start)]))
      ..on('DELETE', '/api/todos/1', body: {'success': true});
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: TodosPage()),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> swipe() async {
      await tester.drag(find.text('کار 1'), const Offset(-600, 0));
      await tester.pumpAndSettle();
    }

    // Undo path: nothing is sent to the server.
    await swipe();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect(find.text('کار 1'), findsNothing);
    await tester.tap(find.text('بازگرداندن'));
    await tester.pumpAndSettle(const Duration(seconds: 6));
    expect(find.text('کار 1'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'DELETE'), isEmpty);

    // Cancel in the dialog keeps the item.
    await swipe();
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(find.text('کار 1'), findsOneWidget);

    // Confirmed and not undone: deleted once the SnackBar closes.
    await swipe();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(api.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    expect(find.text('کار 1'), findsNothing);
  });

  testWidgets('toggle flips at once and reverts on failure', (tester) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day, 9).toIso8601String();
    final api = FakeApi()
      ..on('GET', '/api/todos', body: _page([_todo(5, start)]))
      ..on(
        'POST',
        '/api/todos/5/toggle-complete',
        body: {'success': true, 'data': _todo(5, start, done: true)},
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
    expect(find.byIcon(Icons.check_circle), findsNothing);
    await tester.tap(find.byIcon(Icons.radio_button_unchecked));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.pumpAndSettle();
    expect(api.requests.last.path, '/api/todos/5/toggle-complete');
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    api.on('POST', '/api/todos/5/toggle-complete', status: 500, body: {});
    await tester.tap(find.byIcon(Icons.check_circle));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
