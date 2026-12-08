import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/hardware/hardware_models.dart';
import 'package:hdashboard/features/hardware/hardware_repository.dart';

/// Filters applied to the hardware list.
class HardwareFilter {
  const HardwareFilter({this.search = '', this.type, this.shutdown, this.mark});

  final String search;
  final String? type;
  final bool? shutdown;
  final bool? mark;

  HardwareFilter copyWith({
    String? search,
    String? type,
    bool? shutdown,
    bool? mark,
    bool clearType = false,
    bool clearShutdown = false,
    bool clearMark = false,
  }) => HardwareFilter(
    search: search ?? this.search,
    type: clearType ? null : (type ?? this.type),
    shutdown: clearShutdown ? null : (shutdown ?? this.shutdown),
    mark: clearMark ? null : (mark ?? this.mark),
  );
}

class HardwareListState {
  const HardwareListState({
    this.filter = const HardwareFilter(),
    this.items = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
  });

  final HardwareFilter filter;
  final List<Hardware> items;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final ApiFailure? error;
  final ApiFailure? loadMoreError;

  HardwareListState copyWith({
    HardwareFilter? filter,
    List<Hardware>? items,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    ApiFailure? error,
    ApiFailure? loadMoreError,
    bool clearError = false,
  }) => HardwareListState(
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

class HardwareListController extends Notifier<HardwareListState> {
  int _generation = 0;

  @override
  HardwareListState build() {
    unawaited(Future.microtask(refresh));
    return const HardwareListState(loading: true);
  }

  Future<void> setFilter(HardwareFilter filter) {
    state = HardwareListState(filter: filter, loading: true);
    return _load(page: 1);
  }

  Future<void> refresh() {
    state = state.copyWith(loading: state.items.isEmpty, clearError: true);
    return _load(page: 1);
  }

  Future<void> loadMore() async {
    if (state.loading || state.loadingMore || !state.hasMore) return;
    if (state.error != null) return;
    state = state.copyWith(loadingMore: true, clearError: true);
    await _load(page: state.page + 1);
  }

  Future<void> _load({required int page}) async {
    final gen = ++_generation;
    final f = state.filter;
    try {
      final p = await ref
          .read(hardwareRepositoryProvider)
          .list(
            page: page,
            search: f.search,
            type: f.type,
            shutdown: f.shutdown,
            mark: f.mark,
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
    } on ApiFailure catch (e) {
      if (gen != _generation) return;
      state = page == 1
          ? state.copyWith(loading: false, error: e)
          : state.copyWith(loadingMore: false, loadMoreError: e);
    }
  }
}

final NotifierProvider<HardwareListController, HardwareListState>
hardwareListControllerProvider =
    NotifierProvider.autoDispose<HardwareListController, HardwareListState>(
      HardwareListController.new,
    );

final FutureProvider<HardwareStats> hardwareStatsProvider =
    FutureProvider.autoDispose<HardwareStats>(
      (ref) => ref.watch(hardwareRepositoryProvider).stats(),
    );

// Family type is inferred by Riverpod.
// ignore: specify_nonobvious_property_types
final hardwareDetailProvider = FutureProvider.autoDispose.family<Hardware, int>(
  (ref, id) => ref.watch(hardwareRepositoryProvider).get(id),
);
