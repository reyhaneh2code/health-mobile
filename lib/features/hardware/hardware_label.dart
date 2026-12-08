/// Result of interpreting a scanned code.
sealed class ScanResult {
  const ScanResult();
}

/// A label printed by this app: open the hardware directly.
class ScanHardwareId extends ScanResult {
  const ScanHardwareId(this.id);

  final int id;
}

/// Any other code (MAC, PC name, ...): search for it.
class ScanSearch extends ScanResult {
  const ScanSearch(this.query);

  final String query;
}

/// Label format `HDASH:HW:<id>` shared with the printed QR stickers.
abstract final class HardwareLabel {
  static const prefix = 'HDASH:HW:';

  static String encode(int id) => '$prefix$id';

  /// Returns null for an empty code.
  static ScanResult? parse(String raw) {
    final code = raw.trim();
    if (code.isEmpty) return null;
    if (code.toUpperCase().startsWith(prefix)) {
      final id = int.tryParse(code.substring(prefix.length).trim());
      if (id != null && id > 0) return ScanHardwareId(id);
    }
    return ScanSearch(code);
  }
}
