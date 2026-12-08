import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/hardware/hardware_controller.dart';
import 'package:hdashboard/features/hardware/hardware_models.dart';
import 'package:hdashboard/features/hardware/hardware_qr_dialog.dart';
import 'package:hdashboard/features/hardware/hardware_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Read-only detail of a hardware record plus its change history.
class HardwareDetailPage extends ConsumerWidget {
  const HardwareDetailPage({required this.hardwareId, super.key});

  final int hardwareId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(hardwareDetailProvider(hardwareId));
    return Scaffold(
      appBar: AppBar(
        title: Text(async.value?.pcName ?? 'جزئیات سخت‌افزار'),
        actions: [
          if (async.value != null)
            IconButton(
              tooltip: 'برچسب QR',
              icon: const Icon(Icons.qr_code_2),
              onPressed: () => unawaited(
                showHardwareQr(
                  context,
                  id: async.value!.id,
                  name: async.value!.pcName,
                ),
              ),
            ),
        ],
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          message: e is ApiFailure
              ? (e.kind == ApiFailureKind.forbidden
                    ? 'به این سخت‌افزار دسترسی ندارید.'
                    : e.message)
              : 'خطای نامشخص رخ داد.',
          onRetry: () => ref.invalidate(hardwareDetailProvider(hardwareId)),
        ),
        data: (h) => ListView(
          children: [
            ..._rows(h),
            const Divider(),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('تاریخچه تغییرات'),
            ),
            HardwareAuditList(hardwareId: hardwareId),
          ],
        ),
      ),
    );
  }

  List<Widget> _rows(Hardware h) {
    final entries = <(String, String?, bool)>[
      ('نام سیستم', h.pcName, false),
      ('مسئول', h.personName, false),
      ('واحد', h.unitName, false),
      ('نوع', h.type, false),
      ('سیستم‌عامل', h.os, false),
      ('IP معتبر', h.ipValid, true),
      ('IP محلی', h.ipLocal, true),
      ('MAC', h.mac, true),
      ('نوع شبکه', h.netType, false),
      ('سوئیچ / پورت', [?h.switchName, ?h.port].join(' / '), true),
      ('VLAN', h.vlan, true),
      ('مادربرد', h.motherboard, false),
      ('پردازنده', h.cpu, false),
      ('RAM', h.ram, false),
      ('هارد', h.hdd, false),
      ('وضعیت', h.shutdown ? 'خاموش' : 'روشن', false),
      ('علامت‌گذاری', h.mark ? 'بله' : 'خیر', false),
      ('آخرین نظافت', h.cleanAt, false),
      (
        'آخرین ویرایش',
        h.updatedAt == null ? null : JalaliFormat.dateTime(h.updatedAt!),
        false,
      ),
      ('توضیحات', h.comments, false),
    ];
    return [
      for (final (label, value, ltr) in entries)
        if (value != null && value.isNotEmpty)
          ListTile(
            dense: true,
            title: Text(label),
            subtitle: Text(
              value,
              textDirection: ltr ? TextDirection.ltr : null,
              textAlign: TextAlign.start,
            ),
          ),
    ];
  }
}

/// Audit history with a "load more" button.
class HardwareAuditList extends ConsumerStatefulWidget {
  const HardwareAuditList({required this.hardwareId, super.key});

  final int hardwareId;

  @override
  ConsumerState<HardwareAuditList> createState() => _HardwareAuditListState();
}

class _HardwareAuditListState extends ConsumerState<HardwareAuditList> {
  final _items = <HardwareAudit>[];
  var _page = 0;
  var _hasMore = true;
  var _loading = false;
  ApiFailure? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await ref
          .read(hardwareRepositoryProvider)
          .audits(widget.hardwareId, page: _page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.items);
        _page = p.currentPage;
        _hasMore = p.hasMore;
        _loading = false;
      });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final a in _items) _AuditTile(audit: a),
        if (_items.isEmpty && !_loading && _error == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('تغییری ثبت نشده است.'),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_error != null)
          TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: Text('${_error!.message} - تلاش مجدد'),
          ),
        if (_hasMore && !_loading && _error == null && _items.isNotEmpty)
          TextButton(onPressed: _load, child: const Text('بارگذاری بیشتر')),
      ],
    );
  }
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.audit});

  final HardwareAudit audit;

  @override
  Widget build(BuildContext context) {
    final a = audit;
    final jalali = a.createdAtJalali;
    final at = a.createdAt;
    final when = jalali != null
        ? Digits.toPersian(jalali)
        : (at == null ? '' : JalaliFormat.dateTime(at));
    final who = [?a.userName, ?a.sourceLabel].join(' · ');
    return ExpansionTile(
      title: Text(a.actionLabel),
      subtitle: Text([when, who].where((e) => e.isNotEmpty).join(' — ')),
      children: [
        for (final c in a.changes)
          ListTile(
            dense: true,
            title: Text(hardwareFieldLabel(c.field)),
            subtitle: Text('${c.oldValue ?? '—'}  ←  ${c.newValue ?? '—'}'),
          ),
      ],
    );
  }
}
