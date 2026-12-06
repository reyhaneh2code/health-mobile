import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';

void main() {
  test('date and long date', () {
    final dt = DateTime(2025, 3, 21, 12); // 1 Farvardin 1404
    expect(JalaliFormat.date(dt), '۱۴۰۴/۰۱/۰۱');
    expect(JalaliFormat.dateLong(dt), '۱ فروردین ۱۴۰۴');
    expect(
      JalaliFormat.dateTime(DateTime(2025, 3, 21, 9, 5)),
      '۱۴۰۴/۰۱/۰۱ ۰۹:۰۵',
    );
  });

  test('year boundary and leap year', () {
    // 1403 is leap: 30 Esfand 1403 = 2025-03-20.
    expect(JalaliFormat.date(DateTime(2025, 3, 20, 12)), '۱۴۰۳/۱۲/۳۰');
    // 1404 is not leap: 29 Esfand 1404 = 2026-03-20.
    expect(JalaliFormat.date(DateTime(2026, 3, 20, 12)), '۱۴۰۴/۱۲/۲۹');
    expect(JalaliFormat.date(DateTime(2026, 3, 21, 12)), '۱۴۰۵/۰۱/۰۱');
  });

  test('toIso round trips and rejects invalid dates', () {
    final iso = JalaliFormat.toIso(1403, 12, 30, hour: 10);
    final back = JalaliFormat.parse(iso)!;
    expect(JalaliFormat.date(back), '۱۴۰۳/۱۲/۳۰');
    expect(JalaliFormat.toIsoDate(1404, 1, 1), '2025-03-21');
    expect(() => JalaliFormat.toIso(1404, 12, 30), throwsArgumentError);
  });

  test('parse', () {
    expect(JalaliFormat.parse(null), isNull);
    expect(JalaliFormat.parse('bad'), isNull);
    expect(JalaliFormat.parse('2025-03-21T08:30:00.000000Z'), isNotNull);
  });

  test('relative', () {
    final now = DateTime(2025, 3, 21, 12);
    expect(JalaliFormat.relative(now, now: now), 'اکنون');
    expect(
      JalaliFormat.relative(now.subtract(const Duration(minutes: 5)), now: now),
      '۵ دقیقه پیش',
    );
    expect(
      JalaliFormat.relative(now.subtract(const Duration(hours: 3)), now: now),
      '۳ ساعت پیش',
    );
    expect(
      JalaliFormat.relative(now.subtract(const Duration(days: 2)), now: now),
      '۲ روز پیش',
    );
    expect(
      JalaliFormat.relative(now.subtract(const Duration(days: 30)), now: now),
      '۱۴۰۳/۱۲/۰۱',
    );
  });
}
