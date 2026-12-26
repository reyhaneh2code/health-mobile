import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/notifications/background/local_notifier.dart';
import 'package:hdashboard/features/notifications/background/notification_checker.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';
import 'package:hdashboard/features/notifications/unread_count_controller.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:workmanager/workmanager.dart';

/// Unique name and task name of the periodic check.
const backgroundCheckName = 'hdash.notifications.check';

/// Android's minimum period for periodic work.
const backgroundCheckInterval = Duration(minutes: 15);

/// Secure-storage backed [SeenStore].
class SecureSeenStore implements SeenStore {
  SecureSeenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'notified_ids';
  final FlutterSecureStorage _storage;

  @override
  Future<List<String>?> read() async {
    final raw = await _storage.read(key: _key);
    return raw?.split(',').where((e) => e.isNotEmpty).toList();
  }

  @override
  Future<void> write(List<String> ids) =>
      _storage.write(key: _key, value: ids.join(','));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Registers and cancels the periodic check.
abstract class BackgroundScheduler {
  Future<void> start();
  Future<void> stop();
}

/// WorkManager implementation. Failures are swallowed: background alerts are
/// a convenience and must never break the app (or widget tests).
class WorkmanagerScheduler implements BackgroundScheduler {
  @override
  Future<void> start() async {
    try {
      await Workmanager().initialize(backgroundCallbackDispatcher);
      await Workmanager().registerPeriodicTask(
        backgroundCheckName,
        backgroundCheckName,
        frequency: backgroundCheckInterval,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } on Object {
      // Not available on this platform.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await Workmanager().cancelByUniqueName(backgroundCheckName);
    } on Object {
      // Nothing to cancel.
    }
  }
}

/// Entry point of the background isolate.
@pragma('vm:entry-point')
void backgroundCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != backgroundCheckName) return true;
    try {
      await runBackgroundCheck();
    } on Object {
      // Try again at the next period.
    }
    return true;
  });
}

/// One background pass: poll, then raise local alerts for new items.
/// Does nothing when signed out. A 401 is ignored here; the app handles the
/// expired session when it is next opened.
Future<void> runBackgroundCheck({
  TokenStore? tokens,
  ServerUrlStore? servers,
  SeenStore? seen,
  LocalNotifier? notifier,
}) async {
  final tokenStore = tokens ?? SecureTokenStore();
  final token = await tokenStore.read();
  if (token == null || token.isEmpty) return;
  final url = await loadServerUrl(
    servers ?? SecureServerUrlStore(),
    AppConfig.fromEnvironment().apiBaseUrl,
  );
  final client = ApiClient(baseUrl: url, tokenStore: tokenStore);
  try {
    final checker = NotificationChecker(
      store: seen ?? SecureSeenStore(),
      fetchUnreadCount: () async {
        final res = await client.getConditional(unreadCountPath);
        final json = res.body;
        if (json is Map && json['count'] is num) {
          return (json['count']! as num).toInt();
        }
        throw const FormatException('unexpected unread-count payload');
      },
      fetchLatest: () async => (await client.getPage(
        '/api/notifications',
        AppNotification.fromJson,
        query: {'page': 1},
      )).items,
    );
    final fresh = await checker.check();
    if (fresh.isEmpty) return;
    final shower = notifier ?? PluginLocalNotifier();
    if (shower is PluginLocalNotifier && notifier == null) {
      await shower.initialize();
    }
    await shower.show(fresh);
  } on ApiFailure {
    // Offline or server error: skip this round.
  } finally {
    client.dispose();
  }
}
