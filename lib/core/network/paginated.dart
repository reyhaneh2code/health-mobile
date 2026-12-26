/// A page of [T] with Laravel pagination info.
class Paginated<T> {
  const Paginated({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
    this.nextCursor,
    this.nextSince,
    this.feedHasMore,
    this.resync = false,
  });

  /// Parses the list shapes the API returns:
  /// - Laravel paginator, flat (`current_page`, `last_page`, `total` on top);
  /// - Laravel resource collection (`data`, `links`, `meta`);
  /// - custom `{data, meta}` (comments, hardware);
  /// - incremental feed `{data, meta: {next_since, next_cursor, has_more}}`
  ///   (`GET /api/notifications?since=` or `?cursor=`).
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
    final hasMore = meta['has_more'];
    return Paginated(
      items: items,
      currentPage: _int(meta['current_page']) ?? 1,
      lastPage: _int(meta['last_page']) ?? 1,
      total: _int(meta['total']) ?? items.length,
      nextCursor: _int(meta['next_cursor']),
      nextSince: meta['next_since'] as String?,
      feedHasMore: hasMore is bool ? hasMore : null,
      resync: meta['resync'] == true,
    );
  }

  final List<T> items;
  final int currentPage;
  final int lastPage;
  final int total;

  /// Incremental feed only: pass back as `cursor` for the next slice.
  final int? nextCursor;

  /// Incremental feed only: ISO-8601 UTC watermark to pass back as `since`.
  final String? nextSince;

  /// Incremental feed only: the server's `has_more`.
  final bool? feedHasMore;

  /// The server could not replay the cursor (swept rows): the page is a full
  /// newest-first page 1 and the client must reset its list.
  final bool resync;

  /// The feed's `has_more` when given, else page-number arithmetic.
  bool get hasMore => feedHasMore ?? currentPage < lastPage;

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
