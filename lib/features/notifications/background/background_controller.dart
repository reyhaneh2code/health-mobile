import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hdashboard/core/router/app_router.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/notifications/background/background_service.dart';
import 'package:hdashboard/features/notifications/background/local_notifier.dart';
import 'package:hdashboard/features/notifications/background/notification_checker.dart';

/// Persists whether background alerts are on (default: on).
abstract class AlertsPrefStore {
  Future<bool> read();
  Future<void> write({required bool enabled});
}

/// Secure-storage backed preference.
class SecureAlertsPrefStore implements AlertsPrefStore {
  SecureAlertsPrefStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'background_alerts';
  final FlutterSecureStorage _storage;

  @override
  Future<bool> read() async {
    try {
      return await _storage.read(key: _key) != 'off';
    } on Object {
      return true;
    }
  }

  @override
  Future<void> write({required bool enabled}) async {
    try {
      await _storage.write(key: _key, value: enabled ? 'on' : 'off');
    } on Object {
      // Keep working with the in-memory value.
    }
  }
}

/// In-memory preference for tests.
class MemoryAlertsPrefStore implements AlertsPrefStore {
  MemoryAlertsPrefStore({this.enabled = true});
  bool enabled;

  @override
  Future<bool> read() async => enabled;

  @override
  Future<void> write({required bool enabled}) async => this.enabled = enabled;
}

final alertsPrefStoreProvider = Provider<AlertsPrefStore>(
  (ref) => SecureAlertsPrefStore(),
);

final backgroundSchedulerProvider = Provider<BackgroundScheduler>(
  (ref) => WorkmanagerScheduler(),
);

final seenStoreProvider = Provider<SeenStore>((ref) => SecureSeenStore());

/// Whether the user wants system alerts for new notifications.
class BackgroundAlertsEnabled extends Notifier<bool> {
  @override
  bool build() {
    unawaited(_load());
    return true;
  }

  bool _touched = false;

  Future<void> _load() async {
    final stored = await ref.read(alertsPrefStoreProvider).read();
    if (!_touched) state = stored;
  }

  Future<void> set({required bool enabled}) async {
    _touched = true;
    state = enabled;
    await ref.read(alertsPrefStoreProvider).write(enabled: enabled);
  }
}

final backgroundAlertsEnabledProvider =
    NotifierProvider<BackgroundAlertsEnabled, bool>(
      BackgroundAlertsEnabled.new,
    );

/// Keeps the periodic check in step with the session and the preference:
/// scheduled while signed in with alerts on, cancelled otherwise. Logging
/// out also forgets which alerts were shown. Watch it once from the app root.
final backgroundSyncProvider = Provider<void>((ref) {
  final status = ref.watch(authControllerProvider);
  final enabled = ref.watch(backgroundAlertsEnabledProvider);
  final scheduler = ref.read(backgroundSchedulerProvider);
  if (status == AuthStatus.signedIn && enabled) {
    unawaited(_enable(ref, scheduler));
  } else if (status != AuthStatus.unknown) {
    unawaited(scheduler.stop());
    if (status == AuthStatus.signedOut) {
      unawaited(_forget(ref));
    }
  }
});

Future<void> _forget(Ref ref) async {
  try {
    await ref.read(seenStoreProvider).clear();
  } on Object {
    // Nothing stored.
  }
}

Future<void> _enable(Ref ref, BackgroundScheduler scheduler) async {
  try {
    final notifier = PluginLocalNotifier();
    void open(String route) {
      if (route.startsWith('/')) ref.read(routerProvider).go(route);
    }

    await notifier.initialize(onTap: open);
    await notifier.requestPermission();
    final launch = await notifier.launchPayload();
    if (launch != null) open(launch);
  } on Object {
    // Alerts are optional; carry on without them.
  }
  await scheduler.start();
}
