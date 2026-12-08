/// Read-only hardware record from `GET /api/hardware`.
class Hardware {
  const Hardware({
    required this.id,
    required this.pcName,
    this.nCode,
    this.type,
    this.os,
    this.ipValid,
    this.ipLocal,
    this.mac,
    this.netType,
    this.switchName,
    this.port,
    this.vlan,
    this.motherboard,
    this.cpu,
    this.ram,
    this.hdd,
    this.comments,
    this.shutdown = false,
    this.mark = false,
    this.cleanAt,
    this.updatedAt,
    this.personName,
    this.unitName,
  });

  factory Hardware.fromJson(Map<String, dynamic> json) {
    final person = json['person'];
    return Hardware(
      id: (json['id'] as num).toInt(),
      pcName: _s(json['pc_name']) ?? '',
      nCode: _s(json['n_code']),
      type: _s(json['type']),
      os: _s(json['os']),
      ipValid: _s(json['ip_valid']),
      ipLocal: _s(json['ip_local']),
      mac: _s(json['mac']),
      netType: _s(json['net_type']),
      switchName: _s(json['switch']),
      port: _s(json['port']),
      vlan: _s(json['vlan']),
      motherboard: _s(json['motherboard']),
      cpu: _s(json['cpu']),
      ram: _s(json['ram']),
      hdd: _s(json['hdd']),
      comments: _s(json['comments']),
      shutdown: json['shutdown'] == true || json['shutdown'] == 1,
      mark: json['mark'] == true || json['mark'] == 1,
      cleanAt: _s(json['clean_at']),
      updatedAt: json['updated_at'] is String
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      personName: person is Map ? _s(person['name']) : null,
      unitName: person is Map ? _s(person['unit']) : null,
    );
  }

  final int id;
  final String pcName;
  final String? nCode;
  final String? type;
  final String? os;
  final String? ipValid;
  final String? ipLocal;
  final String? mac;
  final String? netType;
  final String? switchName;
  final String? port;
  final String? vlan;
  final String? motherboard;
  final String? cpu;
  final String? ram;
  final String? hdd;
  final String? comments;
  final bool shutdown;
  final bool mark;

  /// Last cleaning date, `Y-m-d` as sent by the server.
  final String? cleanAt;
  final DateTime? updatedAt;
  final String? personName;
  final String? unitName;
}

/// `GET /api/hardware/stats`.
class HardwareStats {
  const HardwareStats({
    required this.total,
    required this.shutdown,
    required this.byType,
  });

  factory HardwareStats.fromJson(Map<String, dynamic> json) {
    final raw = json['by_type'];
    final byType = <String, int>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is num) byType[k.toString()] = v.toInt();
      });
    }
    return HardwareStats(
      total: (json['total'] as num?)?.toInt() ?? 0,
      shutdown: (json['shutdown'] as num?)?.toInt() ?? 0,
      byType: byType,
    );
  }

  final int total;
  final int shutdown;
  final Map<String, int> byType;
}

/// One `{field, old, new}` entry of an audit.
class AuditChange {
  const AuditChange({required this.field, this.oldValue, this.newValue});

  final String field;
  final String? oldValue;
  final String? newValue;
}

/// A row of `GET /api/hardware/{id}/audits`.
class HardwareAudit {
  const HardwareAudit({
    required this.id,
    required this.actionLabel,
    required this.changes,
    this.sourceLabel,
    this.createdAt,
    this.createdAtJalali,
    this.userName,
  });

  factory HardwareAudit.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    return HardwareAudit(
      id: (json['id'] as num).toInt(),
      actionLabel: _s(json['action_label']) ?? _s(json['action']) ?? '',
      sourceLabel: _s(json['source_label']) ?? _s(json['source']),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      createdAtJalali: _s(json['created_at_jalali']),
      userName: user is Map ? _s(user['name']) : null,
      changes: _changes(json['changes']),
    );
  }

  final int id;
  final String actionLabel;
  final String? sourceLabel;
  final DateTime? createdAt;

  /// Server-formatted Jalali timestamp, e.g. `1405/09/17 10:30:00`.
  final String? createdAtJalali;
  final String? userName;
  final List<AuditChange> changes;
}

List<AuditChange> _changes(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final e in raw)
      if (e is Map && e['field'] != null)
        AuditChange(
          field: e['field'].toString(),
          oldValue: _s(e['old']),
          newValue: _s(e['new']),
        ),
  ];
}

String? _s(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Persian label of an audited field; unknown names are shown as is.
String hardwareFieldLabel(String field) => switch (field) {
  'n_code' => 'کد ملی مسئول',
  'pc_name' => 'نام سیستم',
  'type' => 'نوع',
  'os' => 'سیستم‌عامل',
  'ip_valid' => 'IP معتبر',
  'ip_local' => 'IP محلی',
  'mac' => 'MAC',
  'net_type' => 'نوع شبکه',
  'switch' => 'سوئیچ',
  'port' => 'پورت',
  'shutdown' => 'خاموش',
  'vlan' => 'VLAN',
  'motherboard' => 'مادربرد',
  'cpu' => 'پردازنده',
  'ram' => 'RAM',
  'hdd' => 'هارد',
  'comments' => 'توضیحات',
  'mark' => 'علامت‌گذاری',
  'clean_at' => 'تاریخ نظافت',
  _ => field,
};
