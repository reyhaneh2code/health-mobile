import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/hardware/hardware_controller.dart';
import 'package:hdashboard/features/hardware/hardware_label.dart';
import 'package:hdashboard/features/hardware/hardware_models.dart';
import 'package:hdashboard/features/hardware/hardware_scan_page.dart';
import 'package:material_ui/material_ui.dart';

/// Hardware list: stats, search, filters, infinite scroll (read-only).
class HardwarePage extends ConsumerStatefulWidget {
  const HardwarePage({super.key});

  @override
  ConsumerState<HardwarePage> createState() => _HardwarePageState();
}

class _HardwarePageState extends ConsumerState<HardwarePage> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 300) {
        unawaited(ref.read(hardwareListControllerProvider.notifier).loadMore());
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final c = ref.read(hardwareListControllerProvider.notifier);
      final f = ref.read(hardwareListControllerProvider).filter;
      unawaited(c.setFilter(f.copyWith(search: text)));
    });
  }

  Future<void> _scan() async {
    final result = await Navigator.of(context).push<ScanResult>(
      MaterialPageRoute(builder: (_) => const HardwareScanPage()),
    );
    if (!mounted || result == null) return;
    switch (result) {
      case ScanHardwareId(:final id):
        context.go('/more/hardware/$id');
      case ScanSearch(:final query):
        _search.text = query;
        final f = ref.read(hardwareListControllerProvider).filter;
        await ref
            .read(hardwareListControllerProvider.notifier)
            .setFilter(f.copyWith(search: query));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(hardwareListControllerProvider);
    final c = ref.read(hardwareListControllerProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('سخت‌افزار'),
        actions: [
          IconButton(
            tooltip: 'اسکن QR / بارکد',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scan,
          ),
        ],
      ),
      body: Column(
        children: [
          const HardwareStatsCards(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              decoration: const InputDecoration(
                hintText: 'جستجوی نام سیستم، IP، مسئول...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          _Filters(state: state, controller: c),
          Expanded(child: _body(state, c)),
        ],
      ),
    );
  }

  Widget _body(HardwareListState state, HardwareListController c) {
    if (state.loading) return const LoadingView();
    if (state.error != null && state.items.isEmpty) {
      return ErrorView(message: state.error!.message, onRetry: c.refresh);
    }
    if (state.items.isEmpty) {
      return const EmptyView(
        message: 'سخت‌افزاری یافت نشد.',
        icon: Icons.computer_outlined,
      );
    }
    return RefreshIndicator(
      onRefresh: c.refresh,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + 1,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          if (i == state.items.length) {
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
            return const SizedBox(height: 24);
          }
          final h = state.items[i];
          return HardwareTile(
            hardware: h,
            onTap: () => context.go('/more/hardware/${h.id}'),
          );
        },
      ),
    );
  }
}

class HardwareTile extends StatelessWidget {
  const HardwareTile({required this.hardware, this.onTap, super.key});

  final Hardware hardware;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final h = hardware;
    final ip = h.ipLocal;
    final parts = [?h.type, ?h.os, ?h.personName, ?h.unitName].join(' · ');
    return ListTile(
      onTap: onTap,
      leading: Icon(
        h.shutdown ? Icons.power_off_outlined : Icons.computer_outlined,
      ),
      title: Text(h.pcName),
      subtitle: Text(parts.isEmpty ? '—' : parts),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (h.mark) const Icon(Icons.flag, size: 18),
          if (ip != null)
            Text(
              Digits.toPersian(ip),
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _Filters extends ConsumerWidget {
  const _Filters({required this.state, required this.controller});

  final HardwareListState state;
  final HardwareListController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = state.filter;
    final types = ref
        .watch(hardwareStatsProvider)
        .maybeWhen(
          data: (s) => s.byType.keys.toList(),
          orElse: () => <String>[],
        );
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          FilterChip(
            label: const Text('خاموش'),
            selected: f.shutdown ?? false,
            onSelected: (v) => unawaited(
              controller.setFilter(
                v
                    ? f.copyWith(shutdown: true)
                    : f.copyWith(clearShutdown: true),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('علامت‌دار'),
            selected: f.mark ?? false,
            onSelected: (v) => unawaited(
              controller.setFilter(
                v ? f.copyWith(mark: true) : f.copyWith(clearMark: true),
              ),
            ),
          ),
          for (final t in types) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(t),
              selected: f.type == t,
              onSelected: (v) => unawaited(
                controller.setFilter(
                  v ? f.copyWith(type: t) : f.copyWith(clearType: true),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Total / shut down / per-type counters from `/api/hardware/stats`.
class HardwareStatsCards extends ConsumerWidget {
  const HardwareStatsCards({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(hardwareStatsProvider);
    return async.when(
      loading: () => const SizedBox(
        height: 72,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (s) => SizedBox(
        height: 76,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          children: [
            _StatCard(label: 'کل', value: s.total),
            _StatCard(label: 'خاموش', value: s.shutdown),
            for (final e in s.byType.entries)
              _StatCard(label: e.key, value: e.value),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(Digits.toPersian('$value'), style: t.titleMedium),
            Text(label, style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}
