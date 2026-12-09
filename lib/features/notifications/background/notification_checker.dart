import 'package:hdashboard/features/notifications/notification_model.dart';

/// Remembers which notification ids the device already announced, so a
/// background check never shows the same one twice.
abstract class SeenStore {
  /// Ids already announced; `null` before the first check ever ran.
  Future<List<String>?> read();

  Future<void> write(List<String> ids);

  /// Forgets everything (logout), so the next user starts clean.
  Future<void> clear();
}

/// In-memory store for tests.
class MemorySeenStore implements SeenStore {
  MemorySeenStore([this._ids]);
  List<String>? _ids;

  @override
  Future<List<String>?> read() async => _ids;

  @override
  Future<void> write(List<String> ids) async => _ids = ids;

  @override
  Future<void> clear() async => _ids = null;
}

/// Decides which unread notifications deserve a local alert.
///
/// Polling replaces push for now (FCM is unreliable in Iran; ntfy arrives
/// with backend B5, #45). The cheap `unread-count` call goes first; the list
/// is only fetched when something is unread.
class NotificationChecker {
  NotificationChecker({
    required this.fetchUnreadCount,
    required this.fetchLatest,
    required this.store,
    this.maxRemembered = 200,
  });

  final Future<int> Function() fetchUnreadCount;
  final Future<List<AppNotification>> Function() fetchLatest;
  final SeenStore store;
  final int maxRemembered;

  /// Returns the unread notifications not announced before, newest first.
  ///
  /// The very first check only records what is already there: installing the
  /// app must not flood the user with old items.
  Future<List<AppNotification>> check() async {
    final count = await fetchUnreadCount();
    final seen = await store.read();
    if (count <= 0 && seen != null) return const [];

    final unread = (await fetchLatest()).where((n) => !n.isRead).toList();
    if (seen == null) {
      await store.write(_cap(unread.map((n) => n.id).toList()));
      return const [];
    }
    final known = seen.toSet();
    final fresh = unread.where((n) => !known.contains(n.id)).toList();
    if (fresh.isNotEmpty) {
      await store.write(_cap([...fresh.map((n) => n.id), ...seen]));
    }
    return fresh;
  }

  List<String> _cap(List<String> ids) =>
      ids.length <= maxRemembered ? ids : ids.sublist(0, maxRemembered);
}
