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
  );
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(ref.watch(apiClientProvider)),
);
