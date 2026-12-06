import 'package:hdashboard/core/i18n/digits.dart';
import 'package:shamsi_date/shamsi_date.dart';

/// Jalali (Shamsi) date helpers. API timestamps are ISO 8601 (UTC or with an
/// offset); they are shown in the device's local time.
abstract final class JalaliFormat {
  static const monthNames = [
    'فروردین',
    'اردیبهشت',
    'خرداد',
    'تیر',
    'مرداد',
    'شهریور',
    'مهر',
    'آبان',
    'آذر',
    'دی',
    'بهمن',
    'اسفند',
  ];

  /// Parses an ISO 8601 string from the API. Returns null if invalid.
  static DateTime? parse(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    return DateTime.tryParse(iso);
  }

  static Jalali _toJalali(DateTime dt) => Jalali.fromDateTime(dt.toLocal());

  /// `۱۴۰۴/۰۹/۱۵`
  static String date(DateTime dt) {
    final j = _toJalali(dt);
    return Digits.toPersian('${j.year}/${_two(j.month)}/${_two(j.day)}');
  }

  /// `۱۵ آذر ۱۴۰۴`
  static String dateLong(DateTime dt) {
    final j = _toJalali(dt);
    return Digits.toPersian('${j.day} ${monthNames[j.month - 1]} ${j.year}');
  }

  /// `۱۴۰۴/۰۹/۱۵ ۱۴:۰۵`
  static String dateTime(DateTime dt) {
    final l = dt.toLocal();
    return Digits.toPersian('${date(l)} ${_two(l.hour)}:${_two(l.minute)}');
  }

  /// Relative time such as «۵ دقیقه پیش»; falls back to the date after a week.
  static String relative(DateTime dt, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final diff = ref.difference(dt);
    if (diff.isNegative) {
      return diff.inMinutes > -1 ? 'اکنون' : dateTime(dt);
    }
    if (diff.inSeconds < 60) return 'اکنون';
    if (diff.inMinutes < 60) {
      return Digits.toPersian('${diff.inMinutes} دقیقه پیش');
    }
    if (diff.inHours < 24) {
      return Digits.toPersian('${diff.inHours} ساعت پیش');
    }
    if (diff.inDays < 7) {
      return Digits.toPersian('${diff.inDays} روز پیش');
    }
    return date(dt);
  }

  /// Converts a Jalali date to an ISO 8601 UTC string for sending to the API.
  /// Throws [ArgumentError] for an invalid Jalali date (e.g. 30 Esfand in a
  /// non-leap year).
  static String toIso(
    int year,
    int month,
    int day, {
    int hour = 0,
    int minute = 0,
  }) {
    final j = _make(year, month, day);
    final g = j.toDateTime();
    return DateTime(
      g.year,
      g.month,
      g.day,
      hour,
      minute,
    ).toUtc().toIso8601String();
  }

  /// Converts a Jalali date to a `yyyy-MM-dd` string (date-only API fields).
  static String toIsoDate(int year, int month, int day) {
    final j = _make(year, month, day);
    final g = j.toDateTime();
    final y = g.year.toString().padLeft(4, '0');
    return '$y-${_two(g.month)}-${_two(g.day)}';
  }

  static Jalali _make(int year, int month, int day) {
    try {
      return Jalali(year, month, day);
    } on Object {
      throw ArgumentError('Invalid Jalali date $year/$month/$day');
    }
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
