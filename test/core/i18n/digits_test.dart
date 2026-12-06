import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/i18n/digits.dart';

void main() {
  test('toLatin converts Persian and Arabic digits', () {
    expect(Digits.toLatin('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
    expect(Digits.toLatin('٠١٢٣٤٥٦٧٨٩'), '0123456789');
    expect(Digits.toLatin('کد ۱۲۳ab'), 'کد 123ab');
  });

  test('toPersian converts Latin digits', () {
    expect(Digits.toPersian('0123456789'), '۰۱۲۳۴۵۶۷۸۹');
    expect(Digits.toPersian(42), '۴۲');
  });

  test('round trip', () {
    expect(Digits.toLatin(Digits.toPersian('0012345678')), '0012345678');
  });
}
