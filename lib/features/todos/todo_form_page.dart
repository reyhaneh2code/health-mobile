import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/jalali_date_dialog.dart';
import 'package:hdashboard/features/todos/todo_models.dart';
import 'package:hdashboard/features/todos/todo_repository.dart';
import 'package:hdashboard/features/todos/todo_validation.dart';
import 'package:material_ui/material_ui.dart';

/// Create (when [todo] is null) or edit a todo. Pops `true` when saved.
class TodoFormPage extends ConsumerStatefulWidget {
  const TodoFormPage({this.todo, this.initialDay, super.key});

  final Todo? todo;

  /// Day pre-filled for a new todo.
  final DateTime? initialDay;

  @override
  ConsumerState<TodoFormPage> createState() => _TodoFormPageState();
}

class _TodoFormPageState extends ConsumerState<TodoFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  DateTime? _start;
  DateTime? _end;
  bool _done = false;
  bool _saving = false;
  String? _error;
  Map<String, List<String>> _server = {};
  String? _rangeError;

  @override
  void initState() {
    super.initState();
    final t = widget.todo;
    _title = TextEditingController(text: t?.title ?? '');
    _start = t?.startAt?.toLocal();
    _end = t?.endAt?.toLocal();
    _done = t?.isCompleted ?? false;
    if (t == null) {
      final d = widget.initialDay ?? DateTime.now();
      _start = DateTime(d.year, d.month, d.day, 9);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime? current, String title) async {
    final day = await pickJalaliDate(context, initial: current, title: title);
    if (day == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current ?? DateTime(2000, 1, 1, 9)),
    );
    if (time == null) return null;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  Future<void> _pickStart() async {
    final v = await _pickDateTime(_start, 'زمان شروع');
    if (v != null) {
      setState(() {
        _start = v;
        _rangeError = TodoValidation.end(_start, _end);
      });
    }
  }

  Future<void> _pickEnd() async {
    final v = await _pickDateTime(_end ?? _start, 'زمان پایان');
    if (v != null) {
      setState(() {
        _end = v;
        _rangeError = TodoValidation.end(_start, _end);
      });
    }
  }

  Future<void> _save() async {
    _server = {};
    final ok = _formKey.currentState!.validate();
    final startErr = TodoValidation.start(_start);
    final rangeErr = TodoValidation.end(_start, _end);
    setState(() => _rangeError = startErr ?? rangeErr);
    if (!ok || startErr != null || rangeErr != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(todoRepositoryProvider);
    try {
      final t = widget.todo;
      if (t == null) {
        await repo.create(title: _title.text, start: _start!, end: _end);
      } else {
        await repo.update(
          t.id,
          title: _title.text,
          start: _start!,
          end: _end,
          isCompleted: _done,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _server = e.fieldErrors;
        _error = e.fieldErrors.isEmpty ? e.message : null;
        _rangeError =
            e.fieldError('start_at') ?? e.fieldError('end_at') ?? _rangeError;
      });
      unawaited(Future.microtask(() => _formKey.currentState?.validate()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.todo != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'ویرایش کار' : 'کار جدید')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _title,
              enabled: !_saving,
              maxLength: TodoValidation.titleMax,
              decoration: const InputDecoration(labelText: 'عنوان'),
              validator: (v) =>
                  TodoValidation.title(v) ?? _server['title']?.firstOrNull,
            ),
            const SizedBox(height: 8),
            _TimeTile(
              label: 'شروع',
              value: _start,
              onTap: _saving ? null : _pickStart,
            ),
            _TimeTile(
              label: 'پایان (اختیاری)',
              value: _end,
              onTap: _saving ? null : _pickEnd,
              onClear: _end == null || _saving
                  ? null
                  : () => setState(() {
                      _end = null;
                      _rangeError = null;
                    }),
            ),
            if (_rangeError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  _rangeError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (editing)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('انجام شده'),
                value: _done,
                onChanged: _saving ? null : (v) => setState(() => _done = v),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(editing ? 'ذخیره' : 'افزودن'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  const _TimeTile({
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_outlined),
      title: Text(label),
      subtitle: Text(v == null ? 'انتخاب نشده' : JalaliFormat.dateTime(v)),
      trailing: onClear == null
          ? null
          : IconButton(
              tooltip: 'پاک کردن',
              icon: const Icon(Icons.clear),
              onPressed: onClear,
            ),
      onTap: onTap,
    );
  }
}
