import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/paginated.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';

class NotificationsRepository {
  NotificationsRepository(this._client);

  final ApiClient _client;

  /// 20 items per page, newest first.
  Future<Paginated<AppNotification>> page(int page) => _client.getPage(
    '/api/notifications',
    AppNotification.fromJson,
    query: {'page': page},
    cache: true,
  );

  /// Incremental feed: rows after [cursor] (the last `next_cursor`), oldest
  /// first. A `meta.resync` answer is a full page 1 (see [Paginated.resync]).
  Future<Paginated<AppNotification>> after(int cursor) => _client.getPage(
    '/api/notifications',
    AppNotification.fromJson,
    query: {'cursor': cursor},
  );

  /// First slice of the incremental feed from a timestamp (inclusive), used
  /// once to obtain the first `next_cursor` since page 1 carries none.
  Future<Paginated<AppNotification>> since(DateTime at) => _client.getPage(
    '/api/notifications',
    AppNotification.fromJson,
    query: {'since': at.toUtc().toIso8601String()},
  );

  /// `POST /api/notifications/{id}/read`.
  Future<void> markRead(String id) async {
    await _client.post('/api/notifications/$id/read');
  }

  /// `POST /api/notifications/read-all`.
  Future<void> markAllRead() async {
    await _client.post('/api/notifications/read-all');
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(apiClientProvider)),
);
