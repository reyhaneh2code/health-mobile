/// A page of [T] with Laravel pagination info.
class Paginated<T> {
  const Paginated({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  /// Parses the three list shapes the API returns:
  /// - Laravel paginator, flat (`current_page`, `last_page`, `total` on top);
  /// - Laravel resource collection (`data`, `links`, `meta`);
  /// - custom `{data, meta}` (comments, hardware).
  factory Paginated.fromJson(
    Object? json,
    T Function(Map<String, dynamic> item) parse,
  ) {
    if (json is List) {
      final items = json.cast<Map<String, dynamic>>().map(parse).toList();
      return Paginated(
        items: items,
        currentPage: 1,
        lastPage: 1,
        total: items.length,
      );
    }
    final map = json! as Map<String, dynamic>;
    final raw = (map['data'] as List?) ?? const [];
    final items = raw.cast<Map<String, dynamic>>().map(parse).toList();
    final meta = map['meta'] is Map<String, dynamic>
        ? map['meta'] as Map<String, dynamic>
        : map;
    return Paginated(
      items: items,
      currentPage: _int(meta['current_page']) ?? 1,
      lastPage: _int(meta['last_page']) ?? 1,
      total: _int(meta['total']) ?? items.length,
    );
  }

  final List<T> items;
  final int currentPage;
  final int lastPage;
  final int total;

  bool get hasMore => currentPage < lastPage;

  static int? _int(Object? v) =>
      v is int ? v : (v is String ? int.tryParse(v) : null);
}

/// Unwraps `{success, data}` envelopes; other payloads are returned as is.
Object? unwrapData(Object? json) {
  if (json is Map<String, dynamic> &&
      json.containsKey('success') &&
      json.containsKey('data')) {
    return json['data'];
  }
  return json;
}
