import 'package:hdashboard/features/tickets/ticket_models.dart' show UnitRef;

/// A calendar to-do from `GET /api/todos`.
class Todo {
  const Todo({
    required this.id,
    required this.title,
    required this.isCompleted,
    this.startAt,
    this.endAt,
    this.unit,
  });

  factory Todo.fromJson(Map<String, dynamic> json) {
    final unit = json['unit'];
    return Todo(
      id: (json['id'] as num).toInt(),
      title: (json['title'] ?? '').toString(),
      isCompleted: json['is_completed'] == true || json['is_completed'] == 1,
      startAt: _date(json['start_at']),
      endAt: _date(json['end_at']),
      unit: unit is Map<String, dynamic> ? UnitRef.fromJson(unit) : null,
    );
  }

  final int id;
  final String title;
  final bool isCompleted;
  final DateTime? startAt;
  final DateTime? endAt;
  final UnitRef? unit;

  /// Copy with a different completion state.
  Todo withCompleted({required bool completed}) => Todo(
    id: id,
    title: title,
    isCompleted: completed,
    startAt: startAt,
    endAt: endAt,
    unit: unit,
  );
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
