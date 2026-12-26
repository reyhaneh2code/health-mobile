import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';

/// The four tabs of the tickets list.
enum TicketTab {
  assigned('ارجاع‌شده به من'),
  open('باز'),
  closed('بسته'),
  all('همه');

  const TicketTab(this.label);

  final String label;

  /// Whether [t] belongs on this tab. The API has no "open"/"closed" filter
  /// (only a single `status`), so those two tabs filter on the client.
  bool accepts(Ticket t) {
    final s = t.status;
    return switch (this) {
      TicketTab.assigned || TicketTab.all => true,
      TicketTab.open => s == null || s.isOpen,
      TicketTab.closed => s != null && s.isClosed,
    };
  }
}

/// Tab and filters currently applied.
class TicketFilter {
  const TicketFilter({
    this.tab = TicketTab.assigned,
    this.status,
    this.priority,
    this.search = '',
    this.unitId,
  });

  final TicketTab tab;
  final TicketStatus? status;
  final TicketPriority? priority;

  /// Free text matched by the server against subject and ticket code.
  final String search;
  final int? unitId;

  TicketFilter copyWith({
    TicketTab? tab,
    TicketStatus? status,
    TicketPriority? priority,
    bool clearStatus = false,
    bool clearPriority = false,
    String? search,
    int? unitId,
    bool clearUnit = false,
  }) => TicketFilter(
    tab: tab ?? this.tab,
    status: clearStatus ? null : (status ?? this.status),
    priority: clearPriority ? null : (priority ?? this.priority),
    search: search ?? this.search,
    unitId: clearUnit ? null : (unitId ?? this.unitId),
  );

  bool get hasFilters =>
      status != null || priority != null || search.isNotEmpty || unitId != null;
}

/// Accumulated pages for the current [TicketFilter].
class TicketsListState {
  const TicketsListState({
    this.filter = const TicketFilter(),
    this.items = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final TicketFilter filter;
  final List<Ticket> items;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final ApiFailure? error;
  final ApiFailure? loadMoreError;

  /// Items the current tab accepts.
  List<Ticket> get visible =>
      items.where(filter.tab.accepts).toList(growable: false);

  TicketsListState copyWith({
    TicketFilter? filter,
    List<Ticket>? items,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    ApiFailure? error,
    ApiFailure? loadMoreError,
    bool clearError = false,
  }) => TicketsListState(
    filter: filter ?? this.filter,
    items: items ?? this.items,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    loading: loading ?? this.loading,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    loadMoreError: clearError ? null : (loadMoreError ?? this.loadMoreError),
  );
}

class TicketsListController extends Notifier<TicketsListState> {
  /// Bumped on every reload so a slow answer for an old filter is dropped.
  int _generation = 0;

  @override
  TicketsListState build() {
    unawaited(Future.microtask(refresh));
    return const TicketsListState(loading: true);
  }

  /// Switches tab. Only the "assigned" tab changes the server query, so
  /// moving between the other tabs reuses the loaded pages.
  Future<void> setTab(TicketTab tab) async {
    final old = state.filter.tab;
    if (tab == old) return;
    final next = state.filter.copyWith(tab: tab);
    if ((tab == TicketTab.assigned) == (old == TicketTab.assigned)) {
      state = state.copyWith(filter: next);
      await _fillIfShort();
      return;
    }
    await _reload(next);
  }

  Future<void> setStatus(TicketStatus? status) => _reload(
    state.filter.copyWith(status: status, clearStatus: status == null),
  );

  Future<void> setPriority(TicketPriority? priority) => _reload(
    state.filter.copyWith(priority: priority, clearPriority: priority == null),
  );

  Future<void> setSearch(String text) {
    final t = text.trim();
    if (t == state.filter.search) return Future.value();
    return _reload(state.filter.copyWith(search: t));
  }

  Future<void> setUnit(int? unitId) =>
      _reload(state.filter.copyWith(unitId: unitId, clearUnit: unitId == null));

  Future<void> clearFilters() => _reload(
    state.filter.copyWith(
      clearStatus: true,
      clearPriority: true,
      clearUnit: true,
      search: '',
    ),
  );

  Future<void> _reload(TicketFilter filter) {
    state = TicketsListState(filter: filter, loading: true);
    return _load(page: 1);
  }

  /// Reloads from page 1 (pull-to-refresh). Keeps the old list on failure.
  Future<void> refresh() {
    state = state.copyWith(loading: state.items.isEmpty, clearError: true);
    return _load(page: 1);
  }

  Future<void> _load({required int page}) async {
    final gen = ++_generation;
    final f = state.filter;
    try {
      final p = await ref
          .read(ticketRepositoryProvider)
          .list(
            page: page,
            status: f.status,
            priority: f.priority,
            assignedToMe: f.tab == TicketTab.assigned,
            search: f.search,
            unitId: f.unitId,
          );
      if (gen != _generation) return;
      final known = page == 1 ? <int>{} : state.items.map((e) => e.id).toSet();
      state = state.copyWith(
        items: [
          if (page > 1) ...state.items,
          ...p.items.where((e) => !known.contains(e.id)),
        ],
        page: page,
        hasMore: p.hasMore,
        loading: false,
        loadingMore: false,
        clearError: true,
      );
      await _fillIfShort();
    } on ApiFailure catch (e) {
      if (gen != _generation) return;
      state = page == 1
          ? state.copyWith(loading: false, error: e)
          : state.copyWith(loadingMore: false, loadMoreError: e);
    }
  }

  /// A client-side tab can leave a page empty; keep fetching until something
  /// shows or the server runs out.
  Future<void> _fillIfShort() async {
    if (state.visible.isEmpty &&
        state.hasMore &&
        state.error == null &&
        state.loadMoreError == null &&
        !state.loading &&
        state.items.isNotEmpty) {
      await loadMore();
    }
  }

  /// Loads the next page when scrolling near the end.
  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    if (state.error != null) return;
    state = state.copyWith(loadingMore: true, clearError: true);
    await _load(page: state.page + 1);
  }
}

final NotifierProvider<TicketsListController, TicketsListState>
ticketsListControllerProvider =
    NotifierProvider.autoDispose<TicketsListController, TicketsListState>(
      TicketsListController.new,
    );
