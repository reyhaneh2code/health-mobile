import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/features/hardware/hardware_label.dart';

void main() {
  test('encode and parse round trip', () {
    final r = HardwareLabel.parse(HardwareLabel.encode(42));
    expect(r, isA<ScanHardwareId>());
    expect((r! as ScanHardwareId).id, 42);
  });

  test('other codes fall back to search', () {
    final r = HardwareLabel.parse('  AA:BB:CC:DD:EE:FF ');
    expect((r! as ScanSearch).query, 'AA:BB:CC:DD:EE:FF');
    expect(HardwareLabel.parse('HDASH:HW:abc'), isA<ScanSearch>());
    expect(HardwareLabel.parse('HDASH:HW:0'), isA<ScanSearch>());
  });

  test('empty code is ignored', () {
    expect(HardwareLabel.parse('   '), isNull);
  });
}
