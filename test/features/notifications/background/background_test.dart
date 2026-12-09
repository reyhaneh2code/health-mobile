import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/notifications/background/background_service.dart';
import 'package:hdashboard/features/notifications/background/local_notifier.dart';
import 'package:hdashboard/features/notifications/background/notification_checker.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';

AppNotification _n(
  String id, {
  bool read = false,
  Map<String, dynamic>? data,
}) => AppNotification(
  id: id,
  type: 't',
  title: 'عنوان $id',
  body: 'متن',
  isRead: read,
  data: data,
);

NotificationChecker _checker({
  required int count,
  required List<AppNotification> latest,
  required SeenStore store,
  List<String>? log,
}) => NotificationChecker(
  store: store,
  fetchUnreadCount: () async => count,
  fetchLatest: () async {
    log?.add('list');
    return latest;
  },
);

class _FakeNotifier implements LocalNotifier {
  List<AppNotification> shown = [];
  @override
  Future<void> show(List<AppNotification> items) async => shown = items;
}

void main() {
  group('NotificationChecker', () {
    test('first run only records, shows nothing', () async {
      final store = MemorySeenStore();
      final fresh = await _checker(
        count: 2,
        latest: [_n('a'), _n('b')],
        store: store,
      ).check();
      expect(fresh, isEmpty);
      expect(await store.read(), ['a', 'b']);
    });

    test('returns only unread items not seen before', () async {
      final store = MemorySeenStore(['a']);
      final fresh = await _checker(
        count: 3,
        latest: [_n('c'), _n('b', read: true), _n('a')],
        store: store,
      ).check();
      expect(fresh.map((n) => n.id), ['c']);
      expect(await store.read(), ['c', 'a']);
      final again = await _checker(
        count: 2,
        latest: [_n('c'), _n('a')],
        store: store,
      ).check();
      expect(again, isEmpty);
    });

    test('zero unread skips the list request', () async {
      final log = <String>[];
      final fresh = await _checker(
        count: 0,
        latest: [_n('a')],
        store: MemorySeenStore(['x']),
        log: log,
      ).check();
      expect(fresh, isEmpty);
      expect(log, isEmpty);
    });

    test('remembered ids are capped', () async {
      final store = MemorySeenStore(['a', 'b']);
      await NotificationChecker(
        store: store,
        maxRemembered: 3,
        fetchUnreadCount: () async => 2,
        fetchLatest: () async => [_n('c'), _n('d')],
      ).check();
      expect(await store.read(), ['c', 'd', 'a']);
    });
  });

  group('planAlerts', () {
    test('empty list gives no alerts', () {
      expect(planAlerts(const []), isEmpty);
    });

    test('routes a ticket alert and collapses extras', () {
      final items = [
        _n('1', data: {'ticket_id': 7}),
        for (var i = 2; i <= 8; i++) _n('$i'),
      ];
      final alerts = planAlerts(items);
      expect(alerts, hasLength(maxIndividualAlerts + 1));
      expect(alerts.first.payload, '/tickets/7');
      expect(alerts.last.body, contains('3'));
      expect(alerts.last.payload, '/notifications');
    });
  });

  group('runBackgroundCheck', () {
    test('does nothing without a token', () async {
      final notifier = _FakeNotifier();
      await runBackgroundCheck(
        tokens: MemoryTokenStore(),
        servers: MemoryServerUrlStore(),
        seen: MemorySeenStore(),
        notifier: notifier,
      );
      expect(notifier.shown, isEmpty);
    });
  });
}
