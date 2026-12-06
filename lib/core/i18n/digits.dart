/// Conversions between Persian/Arabic-Indic digits and Latin digits.
abstract final class Digits {
  static const _persian = '۰۱۲۳۴۵۶۷۸۹';
  static const _arabic = '٠١٢٣٤٥٦٧٨٩';

  /// Replaces Persian and Arabic-Indic digits with Latin digits.
  /// Use for user input such as the national code.
  static String toLatin(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final p = _persian.indexOf(ch);
      final a = _arabic.indexOf(ch);
      if (p >= 0) {
        buffer.write(p);
      } else if (a >= 0) {
        buffer.write(a);
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Replaces Latin digits with Persian digits. Use for display.
  static String toPersian(Object? input) {
    final s = input.toString();
    final buffer = StringBuffer();
    for (final rune in s.runes) {
      final ch = String.fromCharCode(rune);
      final i = '0123456789'.indexOf(ch);
      buffer.write(i >= 0 ? _persian[i] : ch);
    }
    return buffer.toString();
  }
}
