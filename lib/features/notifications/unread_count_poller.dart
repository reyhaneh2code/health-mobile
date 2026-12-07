import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/features/notifications/unread_count_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the unread count fresh while the app is in the foreground: polls
/// every [unreadPollInterval], once more on return from the background,
/// and stops while paused.
class UnreadCountPoller extends ConsumerStatefulWidget {
  const UnreadCountPoller({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<UnreadCountPoller> createState() => _UnreadCountPollerState();
}

class _UnreadCountPollerState extends ConsumerState<UnreadCountPoller>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (ref.read(unreadPollingEnabledProvider)) _start();
  }

  void _start() {
    _timer?.cancel();
    unawaited(ref.read(unreadCountProvider.notifier).refresh());
    _timer = Timer.periodic(
      unreadPollInterval,
      (_) => unawaited(ref.read(unreadCountProvider.notifier).refresh()),
    );
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!ref.read(unreadPollingEnabledProvider)) return;
    if (state == AppLifecycleState.resumed) {
      _start();
    } else {
      _stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
