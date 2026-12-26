import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/tickets/new_ticket_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/tickets_list_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Persian label of a ticket status; same set as the server's
/// `Ticket::STATUS_LABELS` (also served by `GET /api/tickets/meta`).
String ticketStatusLabel(TicketStatus s) => switch (s) {
  TicketStatus.created => 'جدید',
  TicketStatus.forwarded => 'ارجاع شده',
  TicketStatus.accepted => 'در حال پیگیری',
  TicketStatus.completed => 'پایان یافته',
  TicketStatus.rejected => 'رد شده',
};

/// Accent colour of a priority.
Color ticketPriorityColor(TicketPriority? p) => switch (p) {
  TicketPriority.urgent => const Color(0xFFC62828),
  TicketPriority.normal => const Color(0xFFEF6C00),
  TicketPriority.low => const Color(0xFF2E7D32),
  null => const Color(0xFF607D8B),
};

class TicketsPage extends ConsumerStatefulWidget {
  const TicketsPage({super.key});

  @override
  ConsumerState<TicketsPage> createState() => _TicketsPageState();
}

class _TicketsPageState extends ConsumerState<TicketsPage> {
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
      unawaited(ref.read(ticketsListControllerProvider.notifier).loadMore());
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(ticketsListControllerProvider);
    final controller = ref.read(ticketsListControllerProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('تیکت‌ها')),
      floatingActionButton:
          ref.watch(currentCapabilitiesProvider).can(Capability.ticketsCreate)
          ? FloatingActionButton.extended(
              onPressed: () => context.go('/tickets/new'),
              icon: const Icon(Icons.add),
              label: const Text('تیکت جدید'),
            )
          : null,
      body: Column(
        children: [
          _Tabs(state: state, controller: controller),
          _FilterBar(state: state, controller: controller),
          Expanded(child: _body(state, controller)),
        ],
      ),
    );
  }

  Widget _body(TicketsListState state, TicketsListController controller) {
    if (state.loading) return const LoadingView();
    if (state.error != null && state.items.isEmpty) {
      return ErrorView(
        message: state.error!.message,
        onRetry: controller.refresh,
      );
    }
    final items = state.visible;
    if (items.isEmpty && !state.loadingMore && !state.hasMore) {
      return RefreshIndicator(
        onRefresh: controller.refresh,
        child: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: c.maxHeight,
              child: const EmptyView(
                message: 'تیکتی وجود ندارد.',
                icon: Icons.confirmation_number_outlined,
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
        itemCount: items.length + 1,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          if (i == items.length) return _footer(state, controller);
          final t = items[i];
          return TicketCard(
            ticket: t,
            onTap: () => context.go('/tickets/${t.id}'),
          );
        },
      ),
    );
  }

  Widget _footer(TicketsListState state, TicketsListController c) {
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

class _Tabs extends StatelessWidget {
  const _Tabs({required this.state, required this.controller});

  final TicketsListState state;
  final TicketsListController controller;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          for (final t in TicketTab.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                key: ValueKey('tab-${t.name}'),
                label: Text(t.label),
                selected: state.filter.tab == t,
                onSelected: (_) => unawaited(controller.setTab(t)),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.state, required this.controller});

  final TicketsListState state;
  final TicketsListController controller;

  @override
  Widget build(BuildContext context) {
    final f = state.filter;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          _SearchField(controller: controller),
          _UnitFilter(state: state, controller: controller),
          Row(
            children: [
              Expanded(
                child: DropdownButton<TicketStatus?>(
                  key: const ValueKey('filter-status'),
                  isExpanded: true,
                  value: f.status,
                  hint: const Text('همه وضعیت‌ها'),
                  items: [
                    const DropdownMenuItem(child: Text('همه وضعیت‌ها')),
                    for (final s in TicketStatus.values)
                      DropdownMenuItem(
                        value: s,
                        child: Text(ticketStatusLabel(s)),
                      ),
                  ],
                  onChanged: (v) => unawaited(controller.setStatus(v)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<TicketPriority?>(
                  key: const ValueKey('filter-priority'),
                  isExpanded: true,
                  value: f.priority,
                  hint: const Text('همه اولویت‌ها'),
                  items: [
                    const DropdownMenuItem(child: Text('همه اولویت‌ها')),
                    for (final p in TicketPriority.values)
                      DropdownMenuItem(value: p, child: Text(p.label)),
                  ],
                  onChanged: (v) => unawaited(controller.setPriority(v)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Server-side search over subject and ticket code, sent after a short pause.
class _SearchField extends StatefulWidget {
  const _SearchField({required this.controller});

  final TicketsListController controller;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _text = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(widget.controller.setSearch(v)),
    );
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: const ValueKey('ticket-search'),
    controller: _text,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: 'جستجوی موضوع یا کد تیکت',
      prefixIcon: const Icon(Icons.search),
      suffixIcon: _text.text.isEmpty
          ? null
          : IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () {
                _text.clear();
                _debounce?.cancel();
                setState(() {});
                unawaited(widget.controller.setSearch(''));
              },
            ),
    ),
    onChanged: (v) {
      setState(() {});
      _changed(v);
    },
    onSubmitted: (v) {
      _debounce?.cancel();
      unawaited(widget.controller.setSearch(v));
    },
  );
}

/// Unit filter; hidden while the unit list loads or when it is unavailable.
class _UnitFilter extends ConsumerWidget {
  const _UnitFilter({required this.state, required this.controller});

  final TicketsListState state;
  final TicketsListController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(targetUnitsProvider).asData?.value;
    if (units == null || units.isEmpty) return const SizedBox.shrink();
    final selected = state.filter.unitId;
    return DropdownButton<int?>(
      key: const ValueKey('filter-unit'),
      isExpanded: true,
      value: units.any((u) => u.id == selected) ? selected : null,
      hint: const Text('همه واحدها'),
      items: [
        const DropdownMenuItem(child: Text('همه واحدها')),
        for (final u in units)
          DropdownMenuItem(value: u.id, child: Text(u.name)),
      ],
      onChanged: (v) => unawaited(controller.setUnit(v)),
    );
  }
}

/// One ticket in the list.
class TicketCard extends StatelessWidget {
  const TicketCard({required this.ticket, this.now, this.onTap, super.key});

  final Ticket ticket;
  final DateTime? now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = ticket;
    final color = ticketPriorityColor(t.priority);
    final created = t.createdAt;
    final deadline = t.deadline;
    final status = t.status;
    final overdue =
        deadline != null &&
        (t.status?.isOpen ?? true) &&
        deadline.isBefore(now ?? DateTime.now());
    return InkWell(
      key: ValueKey('ticket-${t.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              key: const ValueKey('priority-bar'),
              width: 4,
              height: 64,
              margin: const EdgeInsetsDirectional.only(end: 12),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(t.ticketCode, style: theme.textTheme.labelMedium),
                      const Spacer(),
                      if (created != null)
                        Text(
                          JalaliFormat.relative(created, now: now),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.subject,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (t.unit != null)
                    Text(t.unit!.name, style: theme.textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Pill(
                        text: t.priority?.label ?? t.priorityValue,
                        color: color,
                      ),
                      _Pill(
                        text: status == null
                            ? t.statusName
                            : ticketStatusLabel(status),
                        color: theme.colorScheme.primary,
                      ),
                      if (deadline != null)
                        Text(
                          'مهلت: ${JalaliFormat.date(deadline)}',
                          key: const ValueKey('deadline'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: overdue ? theme.colorScheme.error : null,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
    ),
  );
}
