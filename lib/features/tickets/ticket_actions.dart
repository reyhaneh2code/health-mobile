import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/profile/profile_page.dart';
import 'package:hdashboard/features/tickets/new_ticket_page.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:hdashboard/features/tickets/tickets_list_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Workflow actions on one ticket.
enum TicketAction {
  accept('پذیرش', Icons.check_circle_outline),
  complete('تکمیل', Icons.task_alt),
  assign('ارجاع به کاربر', Icons.person_add_alt),
  forward('ارجاع به واحد', Icons.forward_to_inbox_outlined),
  reject('رد', Icons.block),
  edit('ویرایش', Icons.edit_outlined),
  delete('حذف', Icons.delete_outline);

  const TicketAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Which buttons to show, mirroring the server rules (`TicketController`):
///
/// - accept: the assignee, from `created`/`forwarded`;
/// - complete: the assignee, after `accepted`, with `manage_unit_tickets`;
/// - assign, forward, reject, edit, delete: `manage_unit_tickets`, open only.
///
/// The server stays the authority: a 403/422 is shown as-is.
List<TicketAction> availableTicketActions({
  required TicketDetail ticket,
  required int? currentUserId,
  required Capabilities capabilities,
}) {
  final status = ticket.status;
  if (status == null || status.isClosed) return const [];
  final isAssignee =
      currentUserId != null &&
      (ticket.currentAssigneeId ?? ticket.assignee?.id) == currentUserId;
  final manage = capabilities.can(Capability.ticketsManage);
  return [
    if (isAssignee &&
        (status == TicketStatus.created || status == TicketStatus.forwarded))
      TicketAction.accept,
    if (isAssignee && manage && status == TicketStatus.accepted)
      TicketAction.complete,
    if (manage) ...[
      TicketAction.assign,
      TicketAction.forward,
      TicketAction.reject,
      TicketAction.edit,
      TicketAction.delete,
    ],
  ];
}

const _serverMessages = {
  'Only the assigned user can accept this ticket.':
      'فقط مسئول تیکت می‌تواند آن را بپذیرد.',
  'Only created or forwarded tickets can be accepted.':
      'فقط تیکتِ ایجادشده یا ارجاع‌شده قابل پذیرش است.',
  'Only the assigned user can complete this ticket.':
      'فقط مسئول تیکت می‌تواند آن را تکمیل کند.',
  'Ticket must be accepted before completing.':
      'تیکت باید پیش از تکمیل پذیرفته شود.',
  'Closed tickets cannot be edited.': 'تیکت بسته قابل ویرایش نیست.',
  'Closed tickets cannot be deleted.': 'تیکت بسته قابل حذف نیست.',
  'Ticket no longer exists.': 'این تیکت دیگر وجود ندارد.',
  'Only open tickets can be rejected.': 'فقط تیکت باز قابل رد است.',
  'Closed tickets cannot be forwarded.': 'تیکت بسته قابل ارجاع نیست.',
  'Closed tickets cannot be reassigned.': 'تیکت بسته قابل ارجاع مجدد نیست.',
  'Unit not accessible.': 'این واحد در دسترس شما نیست.',
  'Assignee is deactivated or does not exist.':
      'کاربر انتخاب‌شده غیرفعال است یا وجود ندارد.',
  'Assignee is not in an accessible unit.':
      'کاربر انتخاب‌شده در واحدهای قابل‌دسترس شما نیست.',
};

/// Persian text for a failed action: the known server message when we have
/// a translation, otherwise the client's generic message.
String ticketActionErrorMessage(Object error) {
  if (error is ApiFailure) {
    final known = _serverMessages[error.serverMessage];
    if (known != null) return known;
    final field = error.fieldErrors.values.firstOrNull?.firstOrNull;
    return field ?? error.message;
  }
  return 'خطای نامشخص رخ داد.';
}

/// Row of workflow buttons for [ticket]; empty when none is allowed.
class TicketActionsBar extends ConsumerStatefulWidget {
  const TicketActionsBar({required this.ticket, super.key});

  final TicketDetail ticket;

  @override
  ConsumerState<TicketActionsBar> createState() => _TicketActionsBarState();
}

class _TicketActionsBarState extends ConsumerState<TicketActionsBar> {
  bool _busy = false;

  Future<bool> _confirm(
    String title,
    String text, {
    bool danger = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            key: const ValueKey('confirm-action'),
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأیید'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _perform(
    Future<void> Function() call,
    String success, {
    bool leave = false,
  }) async {
    setState(() => _busy = true);
    try {
      await call();
      ref
        ..invalidate(ticketDetailProvider(widget.ticket.id))
        ..invalidate(ticketsListControllerProvider);
      _snack(success);
      if (leave && mounted) Navigator.of(context).maybePop();
    } on ApiFailure catch (e) {
      _snack(ticketActionErrorMessage(e));
      // A 422 usually means the ticket moved on; show its current state.
      if (e.kind == ApiFailureKind.validation) {
        ref.invalidate(ticketDetailProvider(widget.ticket.id));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onAction(TicketAction a) async {
    final repo = ref.read(ticketRepositoryProvider);
    final id = widget.ticket.id;
    switch (a) {
      case TicketAction.accept:
        if (await _confirm('پذیرش تیکت', 'این تیکت را می‌پذیرید؟')) {
          await _perform(() => repo.accept(id), 'تیکت پذیرفته شد.');
        }
      case TicketAction.complete:
        if (await _confirm('تکمیل تیکت', 'کار این تیکت انجام شده است؟')) {
          await _perform(() => repo.complete(id), 'تیکت تکمیل شد.');
        }
      case TicketAction.delete:
        if (await _confirm(
          'حذف تیکت',
          'تیکت و پیوست‌های آن حذف می‌شود. ادامه می‌دهید؟',
          danger: true,
        )) {
          await _perform(() => repo.delete(id), 'تیکت حذف شد.', leave: true);
        }
      case TicketAction.assign:
        final assigneeId = await showDialog<int>(
          context: context,
          builder: (_) => _AssignDialog(ticketId: id),
        );
        if (assigneeId != null &&
            await _confirm('ارجاع تیکت', 'تیکت به این کاربر ارجاع شود؟')) {
          await _perform(
            () => repo.assign(id, assigneeId: assigneeId),
            'تیکت ارجاع شد.',
          );
        }
      case TicketAction.forward:
        final target = await showDialog<_ForwardResult>(
          context: context,
          builder: (_) => const _ForwardDialog(),
        );
        if (target != null &&
            await _confirm(
              'ارجاع به واحد',
              'تیکت به واحد انتخاب‌شده ارجاع شود؟',
            )) {
          await _perform(
            () => repo.forward(id, unitId: target.unitId, note: target.note),
            'تیکت به واحد ارجاع شد.',
          );
        }
      case TicketAction.reject:
        final reason = await showDialog<String>(
          context: context,
          builder: (_) => const _RejectDialog(),
        );
        if (reason != null &&
            await _confirm(
              'رد تیکت',
              'تیکت رد و بسته می‌شود. ادامه می‌دهید؟',
              danger: true,
            )) {
          await _perform(() => repo.reject(id, reason: reason), 'تیکت رد شد.');
        }
      case TicketAction.edit:
        final edit = await showDialog<_EditResult>(
          context: context,
          builder: (_) => _EditDialog(ticket: widget.ticket),
        );
        if (edit != null) {
          await _perform(
            () => repo.update(
              id,
              subject: edit.subject,
              content: edit.content,
              priority: edit.priority,
            ),
            'تیکت ویرایش شد.',
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(userProfileProvider).value?.id;
    final caps = ref.watch(currentCapabilitiesProvider);
    final actions = availableTicketActions(
      ticket: widget.ticket,
      currentUserId: me,
      capabilities: caps,
    );
    if (actions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final a in actions)
            OutlinedButton.icon(
              key: ValueKey('action-${a.name}'),
              onPressed: _busy ? null : () => unawaited(_onAction(a)),
              icon: Icon(a.icon),
              label: Text(a.label),
            ),
        ],
      ),
    );
  }
}

// ignore: specify_nonobvious_property_types, family type is explicit
final _assigneesProvider = FutureProvider.autoDispose
    .family<List<AssigneeOption>?, int>((ref, ticketId) async {
      try {
        return await ref.watch(ticketRepositoryProvider).assignees(ticketId);
      } on ApiFailure catch (e) {
        // Old server without the endpoint: let the user type a user id.
        if (e.kind == ApiFailureKind.notFound ||
            e.kind == ApiFailureKind.forbidden) {
          return null;
        }
        rethrow;
      }
    });

class _AssignDialog extends ConsumerStatefulWidget {
  const _AssignDialog({required this.ticketId});

  final int ticketId;

  @override
  ConsumerState<_AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends ConsumerState<_AssignDialog> {
  final _manual = TextEditingController();
  int? _selected;

  @override
  void dispose() {
    _manual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_assigneesProvider(widget.ticketId));
    final options = async.value;
    final manual = async.hasValue && options == null;
    final id = manual
        ? int.tryParse(Digits.toLatin(_manual.text.trim()))
        : _selected;
    return AlertDialog(
      title: const Text('ارجاع به'),
      content: async.when(
        loading: () => const SizedBox(
          height: 80,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Text(ticketActionErrorMessage(e)),
        data: (list) => list == null
            ? TextField(
                key: const ValueKey('assignee-manual'),
                controller: _manual,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'شناسه کاربر',
                  helperText: 'فهرست کاربران هنوز از سرور در دسترس نیست.',
                ),
              )
            : SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final o in list)
                      ListTile(
                        key: ValueKey('assignee-${o.id}'),
                        selected: o.id == _selected,
                        leading: Icon(
                          o.id == _selected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                        ),
                        onTap: () => setState(() => _selected = o.id),
                        title: Text(o.name),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          key: const ValueKey('assignee-ok'),
          onPressed: id == null ? null : () => Navigator.pop(context, id),
          child: const Text('ادامه'),
        ),
      ],
    );
  }
}

class _ForwardResult {
  const _ForwardResult(this.unitId, this.note);

  final int unitId;
  final String? note;
}

class _ForwardDialog extends ConsumerStatefulWidget {
  const _ForwardDialog();

  @override
  ConsumerState<_ForwardDialog> createState() => _ForwardDialogState();
}

class _ForwardDialogState extends ConsumerState<_ForwardDialog> {
  final _note = TextEditingController();
  int? _unit;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(targetUnitsProvider);
    return AlertDialog(
      title: const Text('ارجاع به واحد'),
      content: SizedBox(
        width: double.maxFinite,
        child: units.when(
          loading: () => const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Text(ticketActionErrorMessage(e)),
          data: (list) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  key: const ValueKey('forward-unit'),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'واحد مقصد'),
                  initialValue: _unit,
                  items: [
                    for (final u in list)
                      DropdownMenuItem(value: u.id, child: Text(u.name)),
                  ],
                  onChanged: (v) => setState(() => _unit = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('forward-note'),
                  controller: _note,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'توضیح (اختیاری)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          key: const ValueKey('forward-ok'),
          onPressed: _unit == null
              ? null
              : () => Navigator.pop(
                  context,
                  _ForwardResult(_unit!, _note.text.trim()),
                ),
          child: const Text('ادامه'),
        ),
      ],
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('رد تیکت'),
      content: TextField(
        key: const ValueKey('reject-reason'),
        controller: _reason,
        maxLength: 500,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'دلیل (اختیاری)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          key: const ValueKey('reject-ok'),
          onPressed: () => Navigator.pop(context, _reason.text.trim()),
          child: const Text('ادامه'),
        ),
      ],
    );
  }
}

class _EditResult {
  const _EditResult(this.subject, this.content, this.priority);

  final String subject;
  final String content;
  final TicketPriority priority;
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.ticket});

  final TicketDetail ticket;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _subject = TextEditingController(text: widget.ticket.subject);
  late final _content = TextEditingController(text: widget.ticket.content);
  late TicketPriority _priority =
      widget.ticket.priority ?? TicketPriority.normal;

  @override
  void dispose() {
    _subject.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ویرایش تیکت'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('edit-subject'),
              controller: _subject,
              decoration: const InputDecoration(labelText: 'موضوع'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('edit-content'),
              controller: _content,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'شرح'),
            ),
            const SizedBox(height: 12),
            SegmentedButton<TicketPriority>(
              segments: [
                for (final p in TicketPriority.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_priority},
              onSelectionChanged: (s) => setState(() => _priority = s.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('انصراف'),
        ),
        FilledButton(
          key: const ValueKey('edit-save'),
          onPressed: () {
            final s = _subject.text.trim();
            final c = _content.text.trim();
            if (s.isEmpty || c.isEmpty) return;
            Navigator.pop(context, _EditResult(s, c, _priority));
          },
          child: const Text('ذخیره'),
        ),
      ],
    );
  }
}
