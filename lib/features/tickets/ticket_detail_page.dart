import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/tickets/attachment_tile.dart';
import 'package:hdashboard/features/tickets/attachment_upload.dart';
import 'package:hdashboard/features/tickets/ticket_actions.dart';
import 'package:hdashboard/features/tickets/ticket_comments.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:hdashboard/features/tickets/tickets_page.dart';
import 'package:material_ui/material_ui.dart';

/// Loads one ticket (`GET /api/tickets/{id}`).
// ignore: specify_nonobvious_property_types
final ticketDetailProvider = FutureProvider.autoDispose
    .family<TicketDetail, int>(
      (ref, id) => ref.watch(ticketRepositoryProvider).get(id),
    );

/// Message for a failed load; 403 (`Unit not accessible.`) is spelled out.
String ticketLoadErrorMessage(Object error) {
  if (error is ApiFailure) {
    if (error.kind == ApiFailureKind.forbidden) {
      return 'به این تیکت دسترسی ندارید.';
    }
    return error.message;
  }
  return 'خطای نامشخص رخ داد.';
}

/// The actor's display name (backend B8, #48); never the national code. Falls
/// back to the id for an older server or an actor without a person record.
String ticketUserLabel(UserRef? ref, int? fallbackId) {
  final name = ref?.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final id = ref?.id ?? fallbackId;
  return id == null ? '—' : Digits.toPersian('کاربر #$id');
}

class TicketDetailPage extends ConsumerWidget {
  const TicketDetailPage({required this.ticketId, super.key});

  final int ticketId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(ticketDetailProvider(ticketId));
    return Scaffold(
      appBar: AppBar(title: Text(async.value?.ticketCode ?? 'جزئیات تیکت')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: ticketLoadErrorMessage(e),
          onRetry: (e is ApiFailure && e.kind == ApiFailureKind.forbidden)
              ? null
              : () => ref.invalidate(ticketDetailProvider(ticketId)),
        ),
        data: (t) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(ticketDetailProvider(ticketId));
            await ref.read(ticketDetailProvider(ticketId).future);
          },
          child: _Body(ticket: t),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.ticket});

  final TicketDetail ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = ticket;
    final color = ticketPriorityColor(t.priority);
    final status = t.status;
    final deadline = t.deadline;
    final overdue =
        deadline != null &&
        (status?.isOpen ?? true) &&
        deadline.isBefore(DateTime.now());
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          t.subject,
          key: const ValueKey('detail-subject'),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Chip(
              label: Text(
                status == null ? t.statusName : ticketStatusLabel(status),
              ),
            ),
            Chip(
              label: Text(t.priority?.label ?? t.priorityValue),
              labelStyle: TextStyle(color: color),
            ),
          ],
        ),
        TicketActionsBar(ticket: t),
        const SizedBox(height: 8),
        _InfoRow(label: 'کد', value: t.ticketCode),
        if (t.unit != null) _InfoRow(label: 'واحد', value: t.unit!.name),
        _InfoRow(label: 'ثبت‌کننده', value: ticketUserLabel(t.user, t.userId)),
        _InfoRow(
          label: 'مسئول',
          value: t.currentAssigneeId == null && t.assignee == null
              ? 'تعیین نشده'
              : ticketUserLabel(t.assignee, t.currentAssigneeId),
        ),
        if (t.createdAt != null)
          _InfoRow(label: 'ایجاد', value: JalaliFormat.dateTime(t.createdAt!)),
        if (deadline != null)
          _InfoRow(
            key: const ValueKey('detail-deadline'),
            label: 'مهلت',
            value: JalaliFormat.dateTime(deadline),
            valueColor: overdue ? theme.colorScheme.error : null,
          ),
        const Divider(height: 32),
        Text('شرح تیکت', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SelectableText(
          t.content,
          key: const ValueKey('detail-content'),
          style: theme.textTheme.bodyLarge,
        ),
        const Divider(height: 32),
        Text('خط زمانی', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (t.activities.isEmpty)
          Text('فعالیتی ثبت نشده است.', style: theme.textTheme.bodySmall)
        else
          for (final a in t.activities) _ActivityTile(activity: a),
        const Divider(height: 32),
        Text('پیوست‌ها', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (t.attachments.isEmpty)
          Text('پیوستی وجود ندارد.', style: theme.textTheme.bodySmall)
        else
          for (final a in t.attachments)
            AttachmentTile(ticketId: t.id, attachment: a),
        if (status?.isOpen ?? true) ...[
          const SizedBox(height: 8),
          AttachmentUploader(
            ticketId: t.id,
            existingCount: t.attachments.length,
          ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'افزودن پیوست به تیکت بسته‌شده ممکن نیست.',
              key: const ValueKey('upload-closed'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        const Divider(height: 32),
        Text('نظرات', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        CommentsSection(ticketId: t.id),
      ],
    );
  }
}

/// `۲۰ کیلوبایت` style size.
String formatFileSize(int bytes) {
  if (bytes < 1024) return Digits.toPersian('$bytes بایت');
  if (bytes < 1024 * 1024) {
    return Digits.toPersian('${(bytes / 1024).round()} کیلوبایت');
  }
  return Digits.toPersian(
    '${(bytes / (1024 * 1024)).toStringAsFixed(1)} مگابایت',
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.valueColor,
    super.key,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.activity});

  final TicketActivity activity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = activity;
    return Padding(
      key: ValueKey('activity-${a.id}'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.circle, size: 10, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.actionLabel, style: theme.textTheme.titleSmall),
                if (a.description != null && a.description!.isNotEmpty)
                  Text(a.description!, style: theme.textTheme.bodyMedium),
                Text(
                  [
                    if (a.userId != null) ticketUserLabel(a.user, a.userId),
                    if (a.createdAt != null)
                      JalaliFormat.dateTime(a.createdAt!),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
