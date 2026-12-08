import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/todos/todo_form_page.dart';
import 'package:hdashboard/features/todos/todo_models.dart';
import 'package:hdashboard/features/todos/todos_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shamsi_date/shamsi_date.dart';

String _time(DateTime d) {
  final l = d.toLocal();
  return Digits.toPersian(
    '${l.hour.toString().padLeft(2, '0')}:'
    '${l.minute.toString().padLeft(2, '0')}',
  );
}

/// «۱۰:۰۰ تا ۱۲:۳۰», or just the start; empty without a start.
String todoTimeRange(Todo t) {
  final s = t.startAt;
  if (s == null) return '';
  final e = t.endAt;
  return e == null ? _time(s) : '${_time(s)} تا ${_time(e)}';
}

class TodosPage extends ConsumerWidget {
  const TodosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(todosControllerProvider);
    final c = ref.read(todosControllerProvider.notifier);
    final j = state.jalali;
    final title = state.view == TodoView.day
        ? JalaliFormat.dateLong(state.day)
        : Digits.toPersian('${JalaliFormat.monthNames[j.month - 1]} ${j.year}');
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'کار جدید',
        onPressed: () => unawaited(openTodoForm(context, c, day: state.day)),
        child: const Icon(Icons.add),
      ),
      appBar: AppBar(
        title: const Text('کارها'),
        actions: [TextButton(onPressed: c.goToday, child: const Text('امروز'))],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SegmentedButton<TodoView>(
              segments: const [
                ButtonSegment(value: TodoView.day, label: Text('روز')),
                ButtonSegment(value: TodoView.month, label: Text('ماه')),
              ],
              selected: {state.view},
              onSelectionChanged: (s) => unawaited(c.setView(s.first)),
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'قبلی',
                onPressed: () => unawaited(c.step(-1)),
                icon: const Icon(Icons.chevron_right),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'بعدی',
                onPressed: () => unawaited(c.step(1)),
                icon: const Icon(Icons.chevron_left),
              ),
            ],
          ),
          Expanded(child: _body(context, state, c)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, TodosState state, TodosController c) {
    if (state.loading && state.items.isEmpty) return const LoadingView();
    if (state.error != null && state.items.isEmpty) {
      return ErrorView(message: state.error!.message, onRetry: c.refresh);
    }
    final Widget list;
    if (state.items.isEmpty) {
      list = LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: box.maxHeight,
            child: EmptyView(
              message: state.view == TodoView.day
                  ? 'کاری برای این روز ثبت نشده.'
                  : 'کاری برای این ماه ثبت نشده.',
              icon: Icons.checklist_outlined,
            ),
          ),
        ),
      );
    } else if (state.view == TodoView.day) {
      list = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          for (final t in state.items) TodoTile(todo: t, controller: c),
        ],
      );
    } else {
      list = _MonthList(state: state, controller: c);
    }
    return RefreshIndicator(onRefresh: c.refresh, child: list);
  }
}

class _MonthList extends StatelessWidget {
  const _MonthList({required this.state, required this.controller});

  final TodosState state;
  final TodosController controller;

  @override
  Widget build(BuildContext context) {
    final byDay = <DateTime, List<Todo>>{};
    for (final t in state.items) {
      final s = t.startAt!.toLocal();
      byDay.putIfAbsent(DateTime(s.year, s.month, s.day), () => []).add(t);
    }
    final days = byDay.keys.toList()..sort();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        for (final d in days) ...[
          ListTile(
            tileColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            dense: true,
            title: Text(
              Digits.toPersian(
                '${Jalali.fromDateTime(d).day} '
                '${JalaliFormat.monthNames[Jalali.fromDateTime(d).month - 1]}',
              ),
            ),
            trailing: Text(Digits.toPersian('${byDay[d]!.length} کار')),
            onTap: () => unawaited(controller.goTo(d, view: TodoView.day)),
          ),
          for (final t in byDay[d]!) TodoTile(todo: t, controller: controller),
        ],
      ],
    );
  }
}

/// Opens the todo form; refreshes the list when something was saved.
Future<void> openTodoForm(
  BuildContext context,
  TodosController c, {
  Todo? todo,
  DateTime? day,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => TodoFormPage(todo: todo, initialDay: day),
    ),
  );
  if (saved ?? false) await c.refresh();
}

class TodoTile extends StatelessWidget {
  const TodoTile({required this.todo, required this.controller, super.key});

  final Todo todo;
  final TodosController controller;

  Future<bool> _confirm(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حذف کار'),
          content: Text('«${todo.title}» حذف شود؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ) ??
      false;

  /// Hides the todo, offers undo, and deletes on the server once the
  /// SnackBar goes away without an undo.
  void _delete(BuildContext context) {
    final messenger = ScaffoldMessenger.of(context);
    controller.hide(todo);
    var undone = false;
    messenger.clearSnackBars();
    final bar = messenger.showSnackBar(
      SnackBar(
        content: const Text('کار حذف شد.'),
        persist: false,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'بازگرداندن',
          onPressed: () {
            undone = true;
            controller.restore(todo);
          },
        ),
      ),
    );
    unawaited(
      bar.closed.then((_) async {
        if (undone) return;
        try {
          await controller.commitDelete(todo);
        } on ApiFailure catch (e) {
          messenger.showSnackBar(SnackBar(content: Text(e.message)));
        }
      }),
    );
  }

  Future<void> _toggle(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.toggle(todo);
    } on ApiFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = todo.isCompleted;
    final parts = [
      todoTimeRange(todo),
      todo.unit?.name ?? '',
    ].where((s) => s.isNotEmpty);
    return Dismissible(
      key: ValueKey('todo-${todo.id}'),
      background: ColoredBox(
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Icon(Icons.delete_outline),
          ),
        ),
      ),
      confirmDismiss: (_) => _confirm(context),
      onDismissed: (_) => _delete(context),
      child: ListTile(
        onTap: () => unawaited(openTodoForm(context, controller, todo: todo)),
        leading: IconButton(
          tooltip: done ? 'علامت‌گذاری به‌عنوان انجام‌نشده' : 'انجام شد',
          onPressed: () => unawaited(_toggle(context)),
          icon: Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            color: done ? const Color(0xFF2E7D32) : null,
            semanticLabel: done ? 'انجام شده' : 'انجام نشده',
          ),
        ),
        title: Text(
          todo.title,
          style: done
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: parts.isEmpty ? null : Text(parts.join(' · ')),
      ),
    );
  }
}
