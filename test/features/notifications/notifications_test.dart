import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';
import 'package:hdashboard/features/notifications/notifications_page.dart';
import 'package:hdashboard/features/notifications/notifications_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/fixtures.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _item(int i, {bool read = true}) => {
  'id': 'n$i',
  'type': 'ticket',
  'title': 'عنوان $i',
  'body': 'متن $i',
  'icon': null,
  'color': null,
  'url': null,
  'data': null,
  'is_read': read,
  'read_at': null,
  'created_at': DateTime.now()
      .subtract(Duration(minutes: i))
      .toUtc()
      .toIso8601String(),
};

Widget _app(ProviderContainer c) => UncontrolledProviderScope(
  container: c,
  child: const MaterialApp(home: NotificationsPage()),
);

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
  test('model parses the fixture', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/notifications', body: fixture('notifications_page'));
    final page = await NotificationsRepository(f.client).page(1);
    expect(page.items, hasLength(2));
    final first = page.items.first;
    expect(first.isRead, isFalse);
    expect(first.color, 'primary');
    expect(first.data, {'ticket_id': 12});
    expect(first.createdAt, isNotNull);
    expect(page.items.last.readAt, isNotNull);
    expect(f.api.requests.single.query['page'], 1);
  });

  test('icon and color mapping fall back safely', () {
    final n = AppNotification.fromJson(_item(1));
    expect(notificationIcon(n), Icons.confirmation_number_outlined);
    final unknown = AppNotification.fromJson({..._item(2), 'type': 'zzz'});
    expect(notificationIcon(unknown), Icons.notifications_outlined);
    const scheme = ColorScheme.light();
    expect(
      notificationColor(
        AppNotification.fromJson({..._item(3), 'color': '#FF0000'}),
        scheme,
      ),
      const Color(0xFFFF0000),
    );
    expect(notificationColor(n, scheme), isNull);
  });

  testWidgets('shows read and unread notifications', (tester) async {
    final api = FakeApi()
      ..on('GET', '/api/notifications', body: fixture('notifications_page'));
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    expect(find.text('تیکت جدید'), findsOneWidget);
    expect(find.text('یادآوری کار'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot')), findsOneWidget);
  });

  testWidgets('empty state', (tester) async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/notifications',
        body: {
          'data': <Object>[],
          'meta': {'current_page': 1, 'last_page': 1, 'total': 0},
        },
      );
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    expect(find.text('اعلانی وجود ندارد.'), findsOneWidget);
  });

  testWidgets('error state with retry', (tester) async {
    final api = FakeApi();
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    expect(find.text('تلاش مجدد'), findsOneWidget);
    api.on('GET', '/api/notifications', body: fixture('notifications_page'));
    await tester.tap(find.text('تلاش مجدد'));
    await tester.pumpAndSettle();
    expect(find.text('تیکت جدید'), findsOneWidget);
  });

  testWidgets('loads the next page on scroll', (tester) async {
    final api = _PageRoutingApi({
      1: {
        'data': [for (var i = 0; i < 20; i++) _item(i)],
        'meta': {'current_page': 1, 'last_page': 2, 'total': 22},
      },
      2: {
        'data': [for (var i = 20; i < 22; i++) _item(i)],
        'meta': {'current_page': 2, 'last_page': 2, 'total': 22},
      },
    });
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    expect(api.requests.map((r) => r.query['page']), [1]);
    await tester.fling(find.byType(ListView), const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    expect(api.requests.map((r) => r.query['page']), [1, 2]);
    await tester.fling(find.byType(ListView), const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    expect(find.text('عنوان 21'), findsOneWidget);
    // No third request: last page reached.
    expect(api.requests, hasLength(2));
  });

  testWidgets('pull to refresh reloads page one', (tester) async {
    final api = FakeApi()
      ..on('GET', '/api/notifications', body: fixture('notifications_page'));
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(_app(c));
    await tester.pumpAndSettle();
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(api.requests, hasLength(2));
  });
}

class _PageRoutingApi extends FakeApi {
  _PageRoutingApi(this.pages);
  final Map<int, Map<String, dynamic>> pages;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    on(
      'GET',
      '/api/notifications',
      body: pages[options.queryParameters['page']],
    );
    return super.fetch(options, requestStream, cancelFuture);
  }
}
