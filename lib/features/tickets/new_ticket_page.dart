import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:hdashboard/features/tickets/tickets_list_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shamsi_date/shamsi_date.dart';

const ticketSubjectMax = 255;
const ticketContentMax = 20000;

/// Client-side checks that mirror the server rules of `POST /api/tickets`.
abstract final class NewTicketValidators {
  static String? subject(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'موضوع را وارد کنید.';
    if (t.length > ticketSubjectMax) {
      return 'موضوع حداکثر $ticketSubjectMax نویسه است.';
    }
    return null;
  }

  static String? content(String? v) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return 'شرح تیکت را وارد کنید.';
    if (t.length > ticketContentMax) {
      return 'شرح حداکثر $ticketContentMax نویسه است.';
    }
    return null;
  }

  static String? unitId(String? v) {
    final n = int.tryParse(Digits.toLatin((v ?? '').trim()));
    if (n == null || n <= 0) return 'شناسه واحد معتبر نیست.';
    return null;
  }
}

/// Target units; a failure leaves the form on a manual unit id field.
final FutureProvider<List<UnitRef>> targetUnitsProvider =
    FutureProvider.autoDispose<List<UnitRef>>(
      (ref) => ref.watch(ticketRepositoryProvider).targetUnits(),
    );

/// Server-provided option labels; falls back to the built-in ones.
final FutureProvider<TicketMeta> ticketMetaProvider =
    FutureProvider.autoDispose<TicketMeta>(
      (ref) => ref.watch(ticketRepositoryProvider).meta(),
    );

class NewTicketPage extends ConsumerStatefulWidget {
  const NewTicketPage({super.key});

  @override
  ConsumerState<NewTicketPage> createState() => _NewTicketPageState();
}

class _NewTicketPageState extends ConsumerState<NewTicketPage> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _content = TextEditingController();
  final _manualUnit = TextEditingController();
  TicketPriority _priority = TicketPriority.normal;
  int? _unitId;
  DateTime? _deadline;
  bool _submitting = false;
  String? _error;
  Map<String, List<String>> _fieldErrors = {};

  @override
  void dispose() {
    _subject.dispose();
    _content.dispose();
    _manualUnit.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _JalaliDateDialog(initial: _deadline),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _submit(bool manualUnit) async {
    // Drop stale server messages first or they would block the resubmit.
    _fieldErrors = {};
    if (!_formKey.currentState!.validate()) return;
    final unitId = manualUnit
        ? int.tryParse(Digits.toLatin(_manualUnit.text.trim()))
        : _unitId;
    if (unitId == null) {
      setState(() => _error = 'واحد مقصد را انتخاب کنید.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final t = await ref
          .read(ticketRepositoryProvider)
          .create(
            subject: _subject.text.trim(),
            content: _content.text.trim(),
            priority: _priority,
            unitId: unitId,
            deadline: _deadline,
          );
      ref.invalidate(ticketsListControllerProvider);
      if (mounted) context.go('/tickets/${t.id}');
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _fieldErrors = e.fieldErrors;
        _error = e.fieldErrors.isEmpty ? e.message : null;
      });
      unawaited(Future.microtask(() => _formKey.currentState?.validate()));
    }
  }

  String? _server(String field) => _fieldErrors[field]?.firstOrNull;

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(targetUnitsProvider);
    final meta = ref.watch(ticketMetaProvider).value ?? TicketMeta.empty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تیکت جدید'),
        leading: BackButton(onPressed: () => context.go('/tickets')),
      ),
      body: units.when(
        loading: () => const LoadingView(),
        error: (e, _) => _form(null, meta, units: null),
        data: (list) => _form(list.isEmpty ? null : list, meta, units: list),
      ),
    );
  }

  Widget _form(
    List<UnitRef>? list,
    TicketMeta meta, {
    required List<UnitRef>? units,
  }) {
    final manual = list == null;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextFormField(
            controller: _subject,
            maxLength: ticketSubjectMax,
            decoration: const InputDecoration(
              labelText: 'موضوع',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                NewTicketValidators.subject(v) ?? _server('subject'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _content,
            maxLength: ticketContentMax,
            minLines: 5,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: 'شرح',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                NewTicketValidators.content(v) ?? _server('content'),
          ),
          const SizedBox(height: 12),
          if (manual) ...[
            const Text(
              'فهرست واحدها از سرور دریافت نشد؛ شناسه واحد مقصد را وارد کنید.',
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _manualUnit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'شناسه واحد مقصد',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  NewTicketValidators.unitId(v) ?? _server('unit_id'),
            ),
            TextButton.icon(
              onPressed: () => ref.invalidate(targetUnitsProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('تلاش مجدد برای دریافت فهرست'),
            ),
          ] else
            DropdownButtonFormField<int>(
              initialValue: _unitId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'واحد مقصد',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final u in list)
                  DropdownMenuItem(value: u.id, child: Text(u.name)),
              ],
              onChanged: (v) => setState(() => _unitId = v),
              validator: (v) =>
                  v == null ? 'واحد مقصد را انتخاب کنید.' : _server('unit_id'),
            ),
          const SizedBox(height: 12),
          SegmentedButton<TicketPriority>(
            segments: [
              for (final p in TicketPriority.values)
                ButtonSegment(value: p, label: Text(meta.priorityLabel(p))),
            ],
            selected: {_priority},
            onSelectionChanged: (s) => setState(() => _priority = s.first),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(
              _deadline == null
                  ? 'مهلت (اختیاری)'
                  : 'مهلت: ${JalaliFormat.dateLong(_deadline!)}',
            ),
            subtitle: _server('deadline') == null
                ? null
                : Text(
                    _server('deadline')!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
            trailing: _deadline == null
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _deadline = null),
                  ),
            onTap: _pickDeadline,
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          FilledButton(
            onPressed: _submitting ? null : () => _submit(manual),
            child: _submitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('ثبت تیکت'),
          ),
        ],
      ),
    );
  }
}

/// Small Jalali date chooser (year, month, day). Returns the end of the
/// chosen day in local time; the repository sends it as ISO 8601 UTC.
class _JalaliDateDialog extends StatefulWidget {
  const _JalaliDateDialog({this.initial});

  final DateTime? initial;

  @override
  State<_JalaliDateDialog> createState() => _JalaliDateDialogState();
}

class _JalaliDateDialogState extends State<_JalaliDateDialog> {
  late final Jalali _today = Jalali.now();
  late int _y;
  late int _m;
  late int _d;

  @override
  void initState() {
    super.initState();
    final j = widget.initial == null
        ? _today
        : Jalali.fromDateTime(widget.initial!.toLocal());
    _y = j.year;
    _m = j.month;
    _d = j.day;
  }

  int get _len => Jalali(_y, _m).monthLength;

  @override
  Widget build(BuildContext context) {
    final years = [for (var i = 0; i <= 3; i++) _today.year + i];
    if (!years.contains(_y)) years.insert(0, _y);
    if (_d > _len) _d = _len;
    return AlertDialog(
      title: const Text('انتخاب مهلت'),
      content: Row(
        children: [
          Expanded(
            child: DropdownButton<int>(
              value: _d,
              isExpanded: true,
              items: [
                for (var i = 1; i <= _len; i++)
                  DropdownMenuItem(value: i, child: Text(Digits.toPersian(i))),
              ],
              onChanged: (v) => setState(() => _d = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButton<int>(
              value: _m,
              isExpanded: true,
              items: [
                for (var i = 1; i <= 12; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(JalaliFormat.monthNames[i - 1]),
                  ),
              ],
              onChanged: (v) => setState(() => _m = v!),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButton<int>(
              value: _y,
              isExpanded: true,
              items: [
                for (final y in years)
                  DropdownMenuItem(value: y, child: Text(Digits.toPersian(y))),
              ],
              onChanged: (v) => setState(() => _y = v!),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: () {
            final g = Jalali(_y, _m, _d).toDateTime();
            Navigator.pop(context, DateTime(g.year, g.month, g.day, 23, 59));
          },
          child: const Text('تایید'),
        ),
      ],
    );
  }
}
