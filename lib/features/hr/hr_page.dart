import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/hr/hr_models.dart';
import 'package:hdashboard/features/hr/hr_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Read-only HR dashboard: stats, trends and an expandable org chart.
/// Shows aggregates only; no individual personnel data.
class HrPage extends ConsumerWidget {
  const HrPage({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(hrStatsProvider)
      ..invalidate(headcountTrendProvider)
      ..invalidate(vacancyTrendProvider)
      ..invalidate(staffingRatioProvider)
      ..invalidate(vacanciesProvider)
      ..invalidate(orgRootsProvider);
    await ref.read(hrStatsProvider.future).then((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('نیروی انسانی')),
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: const [
            HrStatsSection(),
            SizedBox(height: 12),
            _TrendCard(title: 'روند نیرو', headcount: true),
            SizedBox(height: 12),
            _TrendCard(title: 'روند پست‌های خالی', headcount: false),
            SizedBox(height: 12),
            _VacanciesCard(),
            SizedBox(height: 12),
            _OrgChartCard(),
          ],
        ),
      ),
    );
  }
}

String _msg(Object e) =>
    e is ApiFailure ? e.message : 'دریافت اطلاعات ممکن نشد.';

/// Headline numbers and breakdowns.
class HrStatsSection extends ConsumerWidget {
  const HrStatsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(hrStatsProvider);
    return async.when(
      loading: () => const SizedBox(height: 120, child: LoadingView()),
      error: (e, _) => ErrorView(
        message: _msg(e),
        onRetry: () => ref.invalidate(hrStatsProvider),
      ),
      data: (s) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('کل نیروها'),
              trailing: Text(
                Digits.toPersian(s.totalPersonnel),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
          _Breakdown(title: 'به تفکیک سمت', data: s.bySemat),
          _Breakdown(title: 'به تفکیک نوع استخدام', data: s.byEstekhdam),
          _Breakdown(title: 'به تفکیک تحصیلات', data: s.byTahsil),
        ],
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.title, required this.data});

  final String title;
  final Map<String, int> data;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) return const SizedBox.shrink();
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Card(
      child: ExpansionTile(
        title: Text(title),
        children: [
          for (final e in entries)
            ListTile(
              dense: true,
              title: Text(e.key),
              trailing: Text(Digits.toPersian(e.value)),
            ),
        ],
      ),
    );
  }
}

class _TrendCard extends ConsumerWidget {
  const _TrendCard({required this.title, required this.headcount});

  final String title;
  final bool headcount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = headcount ? headcountTrendProvider : vacancyTrendProvider;
    final async = ref.watch(provider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            async.when(
              loading: () => const SizedBox(height: 120, child: LoadingView()),
              error: (e, _) => ErrorView(
                message: _msg(e),
                onRetry: () => ref.invalidate(provider),
              ),
              data: (points) => TrendBars(points: points),
            ),
          ],
        ),
      ),
    );
  }
}

/// Simple monthly bar chart (oldest month first), with Jalali month labels.
class TrendBars extends StatelessWidget {
  const TrendBars({required this.points, super.key});

  final List<TrendPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const Text('داده‌ای موجود نیست.');
    final max = points
        .map((p) => p.count)
        .fold<int>(1, (a, b) => b > a ? b : a);
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 150,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final p in points)
            Expanded(
              child: Tooltip(
                message: '${p.jalaliMonthName}: ${Digits.toPersian(p.count)}',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      Digits.toPersian(p.count),
                      style: const TextStyle(fontSize: 8),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: 90 * (p.count / max),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 4),
                    RotatedBox(
                      quarterTurns: 3,
                      child: Text(
                        p.jalaliMonthName,
                        style: const TextStyle(fontSize: 9),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _VacanciesCard extends ConsumerWidget {
  const _VacanciesCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(vacanciesProvider);
    return async.when(
      loading: () => const SizedBox(height: 80, child: LoadingView()),
      error: (e, _) => ErrorView(
        message: _msg(e),
        onRetry: () => ref.invalidate(vacanciesProvider),
      ),
      data: (v) => Card(
        child: ExpansionTile(
          leading: const Icon(Icons.person_off_outlined),
          title: const Text('واحدهای بدون نیرو'),
          trailing: Text(Digits.toPersian(v.total)),
          children: [
            for (final u in v.items) ListTile(dense: true, title: Text(u.name)),
          ],
        ),
      ),
    );
  }
}

class _OrgChartCard extends ConsumerWidget {
  const _OrgChartCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(orgRootsProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'چارت سازمانی',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            async.when(
              loading: () => const SizedBox(height: 80, child: LoadingView()),
              error: (e, _) => ErrorView(
                message: _msg(e),
                onRetry: () => ref.invalidate(orgRootsProvider),
              ),
              data: (roots) => roots.isEmpty
                  ? const Text('واحدی موجود نیست.')
                  : Column(
                      children: [for (final n in roots) OrgNodeTile(node: n)],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One org-chart unit; children are fetched when first expanded.
class OrgNodeTile extends ConsumerStatefulWidget {
  const OrgNodeTile({required this.node, super.key});

  final OrgNode node;

  @override
  ConsumerState<OrgNodeTile> createState() => _OrgNodeTileState();
}

class _OrgNodeTileState extends ConsumerState<OrgNodeTile> {
  List<OrgNode>? _children;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _children = widget.node.children;
  }

  Future<void> _load() async {
    if (_children != null || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final kids = await ref.read(hrRepositoryProvider).subtree(widget.node.id);
      if (mounted) setState(() => _children = kids);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final subtitle = [
      if (n.unitType != null && n.unitType!.isNotEmpty) n.unitType!,
      '${Digits.toPersian(n.personnelCount)} نفر',
    ].join(' · ');
    final title = Text(n.name);
    if (!n.hasChildren) {
      return ListTile(
        dense: true,
        title: title,
        subtitle: Text(subtitle),
        leading: const Icon(Icons.business_outlined, size: 20),
      );
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsetsDirectional.only(start: 16),
      leading: const Icon(Icons.account_tree_outlined, size: 20),
      title: title,
      subtitle: Text(subtitle),
      onExpansionChanged: (open) {
        if (open) unawaited(_load());
      },
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(),
          ),
        if (_error != null)
          ListTile(
            title: Text(_msg(_error!)),
            trailing: TextButton(
              onPressed: () => unawaited(_load()),
              child: const Text('تلاش مجدد'),
            ),
          ),
        for (final c in _children ?? const <OrgNode>[]) OrgNodeTile(node: c),
      ],
    );
  }
}
