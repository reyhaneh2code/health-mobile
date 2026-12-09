import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hdashboard/features/notifications/notification_destination.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';

/// Shows system notifications for [AppNotification]s.
// ignore: one_member_abstracts, swapped for a fake in tests
abstract class LocalNotifier {
  Future<void> show(List<AppNotification> items);
}

/// Most alerts shown one by one; more collapse into one summary line.
const maxIndividualAlerts = 5;

/// Text of the alerts to raise for [items] (pure, so it can be tested).
List<({int id, String title, String body, String? payload})> planAlerts(
  List<AppNotification> items,
) {
  if (items.isEmpty) return const [];
  final single = items.take(maxIndividualAlerts).toList();
  final alerts = [
    for (final n in single)
      (
        id: n.id.hashCode & 0x7fffffff,
        title: n.title.isEmpty ? 'اعلان جدید' : n.title,
        body: n.body,
        payload: notificationDestination(n),
      ),
  ];
  final extra = items.length - single.length;
  if (extra > 0) {
    alerts.add((
      id: 1,
      title: 'اعلان‌های بیشتر',
      body: '$extra اعلان خوانده‌نشده دیگر دارید',
      payload: '/notifications',
    ));
  }
  return alerts;
}

/// Real implementation on top of `flutter_local_notifications`.
class PluginLocalNotifier implements LocalNotifier {
  PluginLocalNotifier([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const channelId = 'unread_notifications';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      'اعلان‌ها',
      channelDescription: 'اعلان‌های جدید داشبورد سلامت',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  /// Must run before [show]; [onTap] gets the route payload of a tapped alert.
  Future<void> initialize({void Function(String payload)? onTap}) {
    return _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) {
        final p = r.payload;
        if (p != null && p.isNotEmpty) onTap?.call(p);
      },
    );
  }

  /// Android 13+ runtime permission; false when the user declines.
  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// Route of the alert that launched the app, if any.
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp ?? false) {
      return details?.notificationResponse?.payload;
    }
    return null;
  }

  @override
  Future<void> show(List<AppNotification> items) async {
    for (final a in planAlerts(items)) {
      await _plugin.show(
        id: a.id,
        title: a.title,
        body: a.body,
        notificationDetails: _details,
        payload: a.payload,
      );
    }
  }
}
