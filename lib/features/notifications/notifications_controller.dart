import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';
import 'package:hdashboard/features/notifications/notifications_repository.dart';
import 'package:hdashboard/features/notifications/unread_count_controller.dart';

/// Accumulated pages of notifications.
class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final List<AppNotification> items;
  final int page;
  final bool hasMore;

  /// First page (or refresh) in flight with nothing to show yet.
  final bool loading;
  final bool loadingMore;

  /// Failure of the first page.
  final ApiFailure? error;

  /// Failure of a later page; the list stays visible.
  final ApiFailure? loadMoreError;

  NotificationsState copyWith({
    List<AppNotification>? items,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    ApiFailure? error,
    ApiFailure? loadMoreError,
    bool clearError = false,
  }) => NotificationsState(
    items: items ?? this.items,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    loadMoreError: clearError ? null : (loadMoreError ?? this.loadMoreError),
  );
}

class NotificationsController extends Notifier<NotificationsState> {
  @override
  NotificationsState build() {
    unawaited(Future.microtask(refresh));
    return const NotificationsState(loading: true);
  }

  /// Reloads from page 1 (pull-to-refresh). Keeps the old list on failure.
  Future<void> refresh() async {
    state = state.copyWith(loading: state.items.isEmpty, clearError: true);
    try {
      final p = await ref.read(notificationsRepositoryProvider).page(1);
      state = NotificationsState(items: p.items, page: 1, hasMore: p.hasMore);
    } on ApiFailure catch (f) {
      state = state.copyWith(loading: false, error: f);
    }
  }

  /// Marks [n] read right away (optimistic) and rolls back if the server
  /// refuses. Returns the failure, if any. Already-read items are skipped.
  Future<ApiFailure?> markRead(AppNotification n) async {
    final current = state.items.where((e) => e.id == n.id);
    if (current.isEmpty || current.first.isRead) return null;
    _setRead({n.id});
    final unread = ref.read(unreadCountProvider.notifier)..decrementLocal();
    try {
      await ref.read(notificationsRepositoryProvider).markRead(n.id);
      unawaited(unread.refresh());
      return null;
    } on ApiFailure catch (f) {
      _setUnread({n.id});
      unread.restore();
      return _writeFailure(f);
    }
  }

  /// Marks everything read (optimistic, rolled back on failure).
  Future<ApiFailure?> markAllRead() async {
    final before = state.items.where((e) => !e.isRead).map((e) => e.id).toSet();
    _setRead(before);
    final unread = ref.read(unreadCountProvider.notifier);
    final oldCount = ref.read(unreadCountProvider);
    unread.clearLocal();
    try {
      await ref.read(notificationsRepositoryProvider).markAllRead();
      unawaited(unread.refresh());
      return null;
    } on ApiFailure catch (f) {
      _setUnread(before);
      unread.restore(oldCount);
      return _writeFailure(f);
    }
  }

  /// Old tokens (before h-dashboard#1002) lack the write ability: 403.
  ApiFailure _writeFailure(ApiFailure f) {
    if (f.kind != ApiFailureKind.forbidden) return f;
    return ApiFailure(
      kind: f.kind,
      statusCode: f.statusCode,
      serverMessage: f.serverMessage,
      requestId: f.requestId,
      message:
          'نشست شما اجازه تغییر اعلان‌ها را ندارد؛ '
          'یک بار خارج و دوباره وارد شوید.',
    );
  }

  void _setRead(Set<String> ids) => _setFlag(ids, isRead: true);

  void _setUnread(Set<String> ids) => _setFlag(ids, isRead: false);

  void _setFlag(Set<String> ids, {required bool isRead}) {
    state = state.copyWith(
      items: state.items
          .map((e) => ids.contains(e.id) ? e.copyWith(isRead: isRead) : e)
          .toList(),
    );
  }

  /// Loads the next page when scrolling near the end.
  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    if (state.error != null) return;
    state = state.copyWith(loadingMore: true, clearError: true);
    try {
      final p = await ref
          .read(notificationsRepositoryProvider)
          .page(state.page + 1);
      final known = state.items.map((e) => e.id).toSet();
      state = NotificationsState(
        items: [...state.items, ...p.items.where((e) => !known.contains(e.id))],
        page: state.page + 1,
        hasMore: p.hasMore,
      );
    } on ApiFailure catch (f) {
      state = state.copyWith(loadingMore: false, loadMoreError: f);
    }
  }
}

final NotifierProvider<NotificationsController, NotificationsState>
notificationsControllerProvider =
    NotifierProvider.autoDispose<NotificationsController, NotificationsState>(
      NotificationsController.new,
    );
