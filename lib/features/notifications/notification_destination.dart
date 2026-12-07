import 'package:hdashboard/core/router/app_module.dart';
import 'package:hdashboard/features/notifications/notification_model.dart';

/// Maps a notification to an in-app route, or null when it only needs to be
/// marked read (the web URL is never opened: the phone has no web session).
///
/// The backend sends an absolute web URL built with `route('tickets.inbox',
/// $id)`, which becomes `https://host/tickets/inbox?12` (the id is an extra
/// query key), so `data.ticket_id` is preferred and the URL is only parsed
/// as a fallback. See `docs/notifications.md`.
String? notificationDestination(AppNotification n) {
  final ticketId = _positiveInt(n.data?['ticket_id']);
  if (ticketId != null) return '${AppModule.tickets.path}/$ticketId';

  final raw = n.url;
  if (raw == null || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty) return null;

  switch (segments.first) {
    case 'tickets':
      for (final s in segments.skip(1)) {
        final id = _positiveInt(s);
        if (id != null) return '${AppModule.tickets.path}/$id';
      }
      for (final key in uri.queryParameters.keys) {
        final id = _positiveInt(key);
        if (id != null) return '${AppModule.tickets.path}/$id';
      }
      return AppModule.tickets.path;
    case 'todos':
    case 'todo':
    case 'calendar':
      return AppModule.todos.path;
  }
  return null;
}

int? _positiveInt(Object? v) {
  final i = v is num ? v.toInt() : int.tryParse('$v');
  return (i != null && i > 0) ? i : null;
}
