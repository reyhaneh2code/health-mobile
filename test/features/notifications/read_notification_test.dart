import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/notifications/notification_destination.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';
import 'package:hdashboard/features/notifications/notifications_page.dart';
import 'package:hdashboard/features/notifications/unread_count_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _item(
  String id, {
  bool read = false,
  String? url,
  Map<String, dynamic>? data,
}) => {
  'id': id,
  'type': 'ticket_assigned',
  'title': 'عنوان $id',
  'body': 'متن $id',
  'url': url,
  'data': data,
  'is_read': read,
  'created_at': DateTime.now().toUtc().toIso8601String(),
};

AppNotification _n({String? url, Map<String, dynamic>? data}) =>
    AppNotification.fromJson(_item('x', url: url, data: data));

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

Widget _app(ProviderContainer c) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const NotificationsPage()),
      GoRoute(
        path: '/tickets/:id',
        builder: (_, s) => Text('ticket ${s.pathParameters['id']}'),
      ),
      GoRoute(path: '/tickets', builder: (_, _) => const Text('tickets')),
      GoRoute(path: '/todos', builder: (_, _) => const Text('todos')),
    ],
  );
  return UncontrolledProviderScope(
    container: c,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  group('notificationDestination', () {
    test('data.ticket_id wins', () {
      expect(
        notificationDestination(
          _n(url: 'https://h/todos', data: {'ticket_id': 12}),
        ),
        '/tickets/12',
      );
    });

    test('ticket id from the URL path or query key', () {
      expect(
        notificationDestination(_n(url: 'https://h/tickets/7')),
        '/tickets/7',
      );
      expect(
        notificationDestination(_n(url: 'https://h/tickets/inbox?15')),
        '/tickets/15',
      );
      expect(
        notificationDestination(_n(url: 'https://h/tickets/inbox')),
        '/tickets',
      );
    });

    test('todos, calendar, and unknown', () {
      expect(notificationDestination(_n(url: '/todos')), '/todos');
      expect(notificationDestination(_n(url: '/calendar')), '/todos');
      expect(notificationDestination(_n(url: 'https://h/backup')), isNull);
      expect(notificationDestination(_n()), isNull);
    });
  });

  testWidgets('tapping marks read, updates the badge and navigates', (
    tester,
  ) async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/notifications',
        body: _page([
          _item('a', data: {'ticket_id': 12}),
        ]),
      )
      ..on('GET', '/api/user', body: <String, dynamic>{})
      ..on('POST', '/api/notifications/a/read', body: {'success': true});
    final c = _container(api);
    addTearDown(c.dispose);
    c.read(authControllerProvider);
    await tester.pumpWidget(_app(c));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    c.read(unreadCountProvider.notifier).restore(3);
    expect(find.byKey(const ValueKey('unread-dot')), findsOneWidget);

    await tester.tap(find.text('عنوان a'));
    await tester.pumpAndSettle();

    expect(find.text('ticket 12'), findsOneWidget);
    expect(api.requests.where((r) => r.method == 'POST').map((r) => r.path), [
      '/api/notifications/a/read',
    ]);
    expect(c.read(unreadCountProvider), 2);
  });

  testWidgets('a notification without destination only gets marked read', (
    tester,
  ) async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/notifications',
        body: _page([_item('b', url: 'https://h/backup')]),
      )
      ..on('POST', '/api/notifications/b/read', body: {'success': true});
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عنوان b'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsPage), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot')), findsNothing);
  });

  testWidgets('403 rolls back and asks to sign in again', (tester) async {
    final api = FakeApi()
      ..on('GET', '/api/notifications', body: _page([_item('c')]))
      ..on(
        'POST',
        '/api/notifications/c/read',
        status: 403,
        body: {'message': 'Invalid ability provided.'},
      );
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عنوان c'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('unread-dot')), findsOneWidget);
    expect(find.textContaining('خارج و دوباره وارد شوید'), findsOneWidget);
  });

  testWidgets('read all marks every item and zeroes the badge', (tester) async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/notifications',
        body: _page([_item('d'), _item('e'), _item('f', read: true)]),
      )
      ..on('GET', '/api/user', body: <String, dynamic>{})
      ..on('POST', '/api/notifications/read-all', body: {'success': true});
    final c = _container(api);
    addTearDown(c.dispose);
    c.read(authControllerProvider);
    await tester.pumpWidget(_app(c));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    c.read(unreadCountProvider.notifier).restore(2);
    expect(find.byKey(const ValueKey('unread-dot')), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('read-all')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('unread-dot')), findsNothing);
    expect(c.read(unreadCountProvider), 0);
    expect(api.requests.where((r) => r.method == 'POST').map((r) => r.path), [
      '/api/notifications/read-all',
    ]);
  });
}
