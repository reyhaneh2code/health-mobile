import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/todos/todo_models.dart';
import 'package:hdashboard/features/todos/todo_repository.dart';
import 'package:shamsi_date/shamsi_date.dart';

enum TodoView { day, month }

class TodosState {
  const TodosState({
    required this.view,
    required this.day,
    this.items = const [],
    this.loading = false,
    this.error,
  });

  final TodoView view;

  /// Selected day (local midnight). Its Jalali month is the month shown.
  final DateTime day;
  final List<Todo> items;
  final bool loading;
  final ApiFailure? error;

  Jalali get jalali => Jalali.fromDateTime(day);

  TodosState copyWith({
    TodoView? view,
    DateTime? day,
    List<Todo>? items,
    bool? loading,
    ApiFailure? error,
    bool clearError = false,
  }) => TodosState(
    view: view ?? this.view,
    day: day ?? this.day,
    items: items ?? this.items,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

class TodosController extends Notifier<TodosState> {
  int _generation = 0;

  @override
  TodosState build() {
    unawaited(Future.microtask(refresh));
    return TodosState(view: TodoView.day, day: _today(), loading: true);
  }

  Future<void> setView(TodoView view) {
    if (view == state.view) return Future.value();
    state = state.copyWith(view: view, items: const []);
    return refresh();
  }

  /// Moves one day (day view) or one Jalali month (month view).
  Future<void> step(int delta) {
    if (state.view == TodoView.day) {
      final d = state.day;
      return goTo(DateTime(d.year, d.month, d.day + delta));
    }
    final j = state.jalali;
    final total = j.year * 12 + (j.month - 1) + delta;
    final next = Jalali(total ~/ 12, total % 12 + 1);
    final g = next.toDateTime();
    return goTo(DateTime(g.year, g.month, g.day));
  }

  Future<void> goToday() => goTo(_today());

  /// Selects [day]; [view] switches the view in the same step.
  Future<void> goTo(DateTime day, {TodoView? view}) {
    state = state.copyWith(
      day: DateTime(day.year, day.month, day.day),
      view: view,
      items: const [],
    );
    return refresh();
  }

  /// Hides [todo] from the list right away (swipe to delete, before the
  /// server call so the user can still undo).
  void hide(Todo todo) {
    state = state.copyWith(
      items: [
        for (final t in state.items)
          if (t.id != todo.id) t,
      ],
    );
  }

  /// Puts back a hidden todo (undo).
  void restore(Todo todo) {
    final items = [...state.items, todo]
      ..sort((a, b) {
        final x = a.startAt;
        final y = b.startAt;
        if (x == null || y == null) return x == null ? 1 : -1;
        return x.compareTo(y);
      });
    state = state.copyWith(items: items);
  }

  void _replace(Todo todo) {
    state = state.copyWith(
      items: [
        for (final t in state.items)
          if (t.id == todo.id) todo else t,
      ],
    );
  }

  /// Flips completion at once, then confirms with the server. On failure the
  /// previous state is restored and the error rethrown for the caller.
  Future<void> toggle(Todo todo) async {
    _replace(todo.withCompleted(completed: !todo.isCompleted));
    try {
      final saved = await ref
          .read(todoRepositoryProvider)
          .toggleComplete(todo.id);
      _replace(saved);
    } on ApiFailure {
      _replace(todo);
      rethrow;
    }
  }

  /// Deletes on the server; on failure the todo comes back and the error is
  /// rethrown for the caller to show.
  Future<void> commitDelete(Todo todo) async {
    try {
      await ref.read(todoRepositoryProvider).delete(todo.id);
    } on ApiFailure {
      restore(todo);
      rethrow;
    }
  }

  Future<void> refresh() async {
    final gen = ++_generation;
    state = state.copyWith(loading: true, clearError: true);
    final repo = ref.read(todoRepositoryProvider);
    final s = state;
    try {
      final items = s.view == TodoView.day
          ? await repo.forDay(s.day)
          : await repo.forJalaliMonth(s.jalali.year, s.jalali.month);
      if (gen != _generation) return;
      state = state.copyWith(items: items, loading: false);
    } on ApiFailure catch (e) {
      if (gen != _generation) return;
      state = state.copyWith(loading: false, error: e);
    }
  }
}

final NotifierProvider<TodosController, TodosState> todosControllerProvider =
    NotifierProvider.autoDispose<TodosController, TodosState>(
      TodosController.new,
    );
