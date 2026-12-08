/// Client-side checks that mirror `TodoController` validation on the server.
abstract final class TodoValidation {
  static const titleMin = 3;
  static const titleMax = 255;

  /// `title`: required, 3 to 255 characters.
  static String? title(String? value) {
    final t = (value ?? '').trim();
    if (t.isEmpty) return 'عنوان را وارد کنید.';
    if (t.length < titleMin) return 'عنوان حداقل ۳ نویسه باشد.';
    if (t.length > titleMax) return 'عنوان حداکثر ۲۵۵ نویسه باشد.';
    return null;
  }

  /// `start_at` is required.
  static String? start(DateTime? start) =>
      start == null ? 'زمان شروع را مشخص کنید.' : null;

  /// `end_at` is optional but must not be before `start_at`.
  static String? end(DateTime? start, DateTime? end) {
    if (start == null || end == null) return null;
    return end.isBefore(start) ? 'زمان پایان نباید قبل از شروع باشد.' : null;
  }
}
