import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/notifications/notification_destination.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';
import 'package:hdashboard/features/notifications/notifications_controller.dart';
import 'package:material_ui/material_ui.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 300) {
      unawaited(ref.read(notificationsControllerProvider.notifier).loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('اعلان‌ها'),
        actions: [
          IconButton(
            key: const ValueKey('read-all'),
            tooltip: 'خواندن همه',
            icon: const Icon(Icons.done_all),
            onPressed: state.items.any((e) => !e.isRead) ? _readAll : null,
          ),
        ],
      ),
      body: _body(state, controller),
    );
  }

  Future<void> _readAll() async {
    final failure = await ref
        .read(notificationsControllerProvider.notifier)
        .markAllRead();
    if (failure != null && mounted) showErrorSnackBar(context, failure.message);
  }

  Future<void> _open(AppNotification n) async {
    final destination = notificationDestination(n);
    final read = ref.read(notificationsControllerProvider.notifier).markRead(n);
    if (destination != null) context.go(destination);
    final failure = await read;
    if (failure != null && mounted) showErrorSnackBar(context, failure.message);
  }

  Widget _body(NotificationsState state, NotificationsController controller) {
    if (state.loading) return const LoadingView();
    if (state.error != null && state.items.isEmpty) {
      return ErrorView(
        message: state.error!.message,
        onRetry: controller.refresh,
      );
    }
    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: controller.refresh,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: c.maxHeight,
              child: const EmptyView(
                message: 'اعلانی وجود ندارد.',
                icon: Icons.notifications_none,
              ),
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + 1,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          if (i == state.items.length) return _footer(state, controller);
          final n = state.items[i];
          return NotificationTile(notification: n, onTap: () => _open(n));
        },
      ),
    );
  }

  Widget _footer(NotificationsState state, NotificationsController c) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.loadMoreError != null) {
      return TextButton.icon(
        onPressed: c.loadMore,
        icon: const Icon(Icons.refresh),
        label: Text('${state.loadMoreError!.message} - تلاش مجدد'),
      );
    }
    return const SizedBox(height: 16);
  }
}

class NotificationTile extends StatelessWidget {
  const NotificationTile({
    required this.notification,
    this.now,
    this.onTap,
    super.key,
  });

  final AppNotification notification;
  final DateTime? now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = notification;
    final accent =
        notificationColor(n, theme.colorScheme) ?? theme.colorScheme.primary;
    final created = n.createdAt;
    return ListTile(
      key: ValueKey('notification-${n.id}'),
      onTap: onTap,
      tileColor: n.isRead
          ? null
          : theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
      leading: CircleAvatar(
        backgroundColor: accent.withValues(alpha: 0.15),
        foregroundColor: accent,
        child: Icon(notificationIcon(n)),
      ),
      title: Text(
        n.title,
        style: TextStyle(
          fontWeight: n.isRead ? FontWeight.normal : FontWeight.bold,
        ),
      ),
      subtitle: Text(n.body, maxLines: 3, overflow: TextOverflow.ellipsis),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (created != null)
            Text(
              JalaliFormat.relative(created, now: now),
              style: theme.textTheme.bodySmall,
            ),
          if (!n.isRead)
            Container(
              key: const ValueKey('unread-dot'),
              margin: const EdgeInsets.only(top: 6),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}
