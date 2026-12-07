import 'package:material_ui/material_ui.dart';

/// One in-app notification (`GET /api/notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    this.icon,
    this.color,
    this.url,
    this.data,
    this.readAt,
    this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'].toString(),
      type: (json['type'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      icon: json['icon'] as String?,
      color: json['color'] as String?,
      url: json['url'] as String?,
      data: json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : null,
      isRead: json['is_read'] == true || json['is_read'] == 1,
      readAt: _date(json['read_at']),
      createdAt: _date(json['created_at']),
    );
  }

  final String id;
  final String type;
  final String title;
  final String body;
  final String? icon;
  final String? color;
  final String? url;
  final Map<String, dynamic>? data;
  final bool isRead;
  final DateTime? readAt;
  final DateTime? createdAt;

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    icon: icon,
    color: color,
    url: url,
    data: data,
    isRead: isRead ?? this.isRead,
    readAt: readAt,
    createdAt: createdAt,
  );

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;
}

/// Maps the payload's icon name to an [IconData]; unknown names fall back
/// to a bell, with a few type-based defaults.
IconData notificationIcon(AppNotification n) {
  const byName = <String, IconData>{
    'ticket': Icons.confirmation_number_outlined,
    'todo': Icons.checklist,
    'check': Icons.check_circle_outline,
    'alert': Icons.warning_amber_outlined,
    'warning': Icons.warning_amber_outlined,
    'info': Icons.info_outline,
    'comment': Icons.chat_bubble_outline,
    'message': Icons.chat_bubble_outline,
    'hardware': Icons.memory,
    'user': Icons.person_outline,
    'bell': Icons.notifications_outlined,
  };
  return byName[n.icon] ?? byName[n.type] ?? Icons.notifications_outlined;
}

/// Maps the payload's color name (or `#RRGGBB`) to a [Color]; null if unknown
/// so the caller can use the theme.
Color? notificationColor(AppNotification n, ColorScheme scheme) {
  final c = n.color;
  if (c == null || c.isEmpty) return null;
  if (c.startsWith('#') && (c.length == 7)) {
    final v = int.tryParse(c.substring(1), radix: 16);
    return v == null ? null : Color(0xFF000000 | v);
  }
  return switch (c) {
    'primary' => scheme.primary,
    'secondary' => scheme.secondary,
    'success' || 'green' => const Color(0xFF2E7D32),
    'danger' || 'error' || 'red' => scheme.error,
    'warning' || 'orange' || 'yellow' => const Color(0xFFED6C02),
    'info' || 'blue' => const Color(0xFF0277BD),
    _ => null,
  };
}
