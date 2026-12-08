import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:shamsi_date/shamsi_date.dart';

Map<String, int> _counts(Object? raw) {
  if (raw is! Map) return const {};
  return {
    for (final e in raw.entries)
      e.key.toString(): (e.value as num?)?.toInt() ?? 0,
  };
}

/// `GET /api/hr/stats`: aggregates only, never personal data.
class HrStats {
  const HrStats({
    required this.totalPersonnel,
    required this.byUnit,
    required this.bySemat,
    required this.byTahsil,
    required this.byEstekhdam,
    required this.byRadif,
  });

  factory HrStats.fromJson(Map<String, dynamic> j) => HrStats(
    totalPersonnel: (j['total_personnel'] as num?)?.toInt() ?? 0,
    byUnit: _counts(j['by_unit']),
    bySemat: _counts(j['by_semat']),
    byTahsil: _counts(j['by_tahsil']),
    byEstekhdam: _counts(j['by_estekhdam']),
    byRadif: _counts(j['by_radif']),
  );

  final int totalPersonnel;
  final Map<String, int> byUnit;
  final Map<String, int> bySemat;
  final Map<String, int> byTahsil;
  final Map<String, int> byEstekhdam;
  final Map<String, int> byRadif;
}

/// One monthly bucket of a trend (`month` is Gregorian `YYYY-MM`).
class TrendPoint {
  const TrendPoint({required this.month, required this.count});

  factory TrendPoint.fromJson(Map<String, dynamic> j) => TrendPoint(
    month: j['month'] as String? ?? '',
    count: (j['count'] as num?)?.toInt() ?? 0,
  );

  final String month;
  final int count;

  /// Jalali month name for the bucket, e.g. `آذر`; empty if unparsable.
  String get jalaliMonthName {
    final parts = month.split('-');
    if (parts.length != 2) return '';
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (y == null || m == null || m < 1 || m > 12) return '';
    final j = Jalali.fromDateTime(DateTime(y, m, 15));
    return JalaliFormat.monthNames[j.month - 1];
  }
}

/// `GET /api/hr/analytics/staffing-ratio`.
class StaffingRatio {
  const StaffingRatio({required this.byUnitType, required this.bySemat});

  factory StaffingRatio.fromJson(Map<String, dynamic> j) => StaffingRatio(
    byUnitType: _counts(j['by_unit_type']),
    bySemat: _counts(j['by_semat']),
  );

  final Map<String, int> byUnitType;
  final Map<String, int> bySemat;
}

/// A unit without any assigned person (`GET /api/hr/vacancies`).
class Vacancy {
  const Vacancy({required this.id, required this.name});

  factory Vacancy.fromJson(Map<String, dynamic> j) => Vacancy(
    id: (j['id'] as num?)?.toInt() ?? 0,
    name: j['name'] as String? ?? '',
  );

  final int id;
  final String name;
}

/// Vacancies plus the full count (the list is capped by the server).
class VacancyList {
  const VacancyList({required this.items, required this.total});

  final List<Vacancy> items;
  final int total;
}

/// A node of the org chart. [children] is null until the subtree is loaded.
class OrgNode {
  const OrgNode({
    required this.id,
    required this.name,
    required this.personnelCount,
    required this.hasChildren,
    this.unitType,
    this.children,
  });

  factory OrgNode.fromJson(Map<String, dynamic> j) {
    final kids = j['children'];
    final children = kids is List
        ? [
            for (final k in kids)
              if (k is Map<String, dynamic>) OrgNode.fromJson(k),
          ]
        : null;
    return OrgNode(
      id: (j['id'] as num?)?.toInt() ?? 0,
      name: j['name'] as String? ?? '',
      unitType: j['unit_type'] as String?,
      personnelCount: (j['personnel_count'] as num?)?.toInt() ?? 0,
      hasChildren: j['has_children'] is bool
          ? j['has_children'] as bool
          : (children?.isNotEmpty ?? false),
      children: children,
    );
  }

  final int id;
  final String name;
  final String? unitType;
  final int personnelCount;
  final bool hasChildren;
  final List<OrgNode>? children;
}
