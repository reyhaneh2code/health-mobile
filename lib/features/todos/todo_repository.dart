import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/paginated.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/todos/todo_models.dart';
import 'package:shamsi_date/shamsi_date.dart';

/// Reads `GET /api/todos` (needs the `calendar` permission).
class TodoRepository {
  TodoRepository(this._client);

  final ApiClient _client;

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Todos starting on [day] (server filter `date`).
  Future<List<Todo>> forDay(DateTime day) =>
      _all({'date': _ymd(day)}).then(_sorted);

  /// Todos of one Jalali month in a single request: `from`/`to` are the
  /// inclusive Gregorian bounds (backend B10, #50; at most 62 days). A server
  /// without the range filter answers 422, and then the month is read the old
  /// way, one request per Gregorian month it touches.
  Future<List<Todo>> forJalaliMonth(int year, int month) async {
    final range = jalaliMonthRange(year, month);
    try {
      final all = await _all({
        'from': _ymd(range.start),
        'to': _ymd(range.end),
      });
      final seen = <int>{};
      return _sorted([
        for (final t in all)
          if (seen.add(t.id)) t,
      ]);
    } on ApiFailure catch (e) {
      if (e.kind != ApiFailureKind.validation) rethrow;
    }
    return _legacyMonth(range);
  }

  Future<List<Todo>> _legacyMonth(
    ({DateTime start, DateTime end}) range,
  ) async {
    final months = <(int, int)>{
      (range.start.year, range.start.month),
      (range.end.year, range.end.month),
    };
    final seen = <int>{};
    final out = <Todo>[];
    for (final (y, m) in months) {
      for (final t in await _all({'month': m, 'year': y})) {
        final s = t.startAt?.toLocal();
        if (s == null || !seen.add(t.id)) continue;
        final d = DateTime(s.year, s.month, s.day);
        if (!d.isBefore(range.start) && !d.isAfter(range.end)) out.add(t);
      }
    }
    return _sorted(out);
  }

  static Map<String, dynamic> _body({
    required String title,
    required DateTime start,
    DateTime? end,
    bool? isCompleted,
    int? unitId,
  }) => {
    'title': title.trim(),
    'start_at': start.toUtc().toIso8601String(),
    'end_at': end?.toUtc().toIso8601String(),
    'is_completed': ?isCompleted,
    'unit_id': ?unitId,
  };

  /// `POST /api/todos`. Without [unitId] the server uses the user's primary
  /// unit.
  Future<Todo> create({
    required String title,
    required DateTime start,
    DateTime? end,
    int? unitId,
  }) async {
    final res = await _client.post(
      '/api/todos',
      data: _body(title: title, start: start, end: end, unitId: unitId),
    );
    return _parseOne(res);
  }

  /// `PUT /api/todos/{id}`.
  Future<Todo> update(
    int id, {
    required String title,
    required DateTime start,
    DateTime? end,
    bool? isCompleted,
  }) async {
    final res = await _client.put(
      '/api/todos/$id',
      data: _body(
        title: title,
        start: start,
        end: end,
        isCompleted: isCompleted,
      ),
    );
    return _parseOne(res);
  }

  /// `POST /api/todos/{id}/toggle-complete`; returns the server's todo.
  Future<Todo> toggleComplete(int id) async =>
      _parseOne(await _client.post('/api/todos/$id/toggle-complete'));

  /// `DELETE /api/todos/{id}`.
  Future<void> delete(int id) async {
    await _client.delete('/api/todos/$id');
  }

  Todo _parseOne(Object? res) {
    final body = unwrapData(res);
    final map = body is Map<String, dynamic> && body['data'] is Map
        ? body['data'] as Map<String, dynamic>
        : body! as Map<String, dynamic>;
    return Todo.fromJson(map);
  }

  Future<List<Todo>> _all(Map<String, dynamic> filter) async {
    final out = <Todo>[];
    var page = 1;
    while (true) {
      final p = await _client.getPage(
        '/api/todos',
        Todo.fromJson,
        query: {...filter, 'per_page': 100, 'page': page},
        cache: true,
      );
      out.addAll(p.items);
      if (!p.hasMore || page >= 20) return out;
      page++;
    }
  }

  static List<Todo> _sorted(List<Todo> l) => [...l]
    ..sort((a, b) {
      final x = a.startAt;
      final y = b.startAt;
      if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
      return x.compareTo(y);
    });
}

/// First and last Gregorian day (local midnight) of a Jalali month.
({DateTime start, DateTime end}) jalaliMonthRange(int year, int month) {
  final first = Jalali(year, month);
  final last = Jalali(year, month, first.monthLength);
  final s = first.toDateTime();
  final e = last.toDateTime();
  return (
    start: DateTime(s.year, s.month, s.day),
    end: DateTime(e.year, e.month, e.day),
  );
}

final todoRepositoryProvider = Provider<TodoRepository>(
  (ref) => TodoRepository(ref.watch(apiClientProvider)),
);
