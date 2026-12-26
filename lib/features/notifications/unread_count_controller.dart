import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';

/// Poll period for the unread badge: one request a minute, far below the
/// server's 60 requests/minute limit.
const unreadPollInterval = Duration(seconds: 60);

/// Whether the unread poller starts its timer. Tests switch it off so no
/// timer outlives them.
final unreadPollingEnabledProvider = Provider<bool>((ref) => true);

/// Fetches `GET /api/notifications/unread-count` -> `{count}`.
///
/// Sends the last `ETag` as `If-None-Match`; a 304 answers with the previous
/// count and costs no body (B5, #45). The validator is kept in memory only.
class UnreadCountRepository {
  UnreadCountRepository(this._client);

  final ApiClient _client;
  String? _etag;
  int? _last;

  /// Forgets the validator (logout / account switch).
  void reset() {
    _etag = null;
    _last = null;
  }

  Future<int> fetch() async {
    final res = await _client.getConditional(
      unreadCountPath,
      etag: _last == null ? null : _etag,
    );
    if (res.notModified && _last != null) return _last!;
    final json = res.body;
    if (json is Map && json['count'] is num) {
      _last = (json['count']! as num).toInt();
      _etag = res.etag;
      return _last!;
    }
    throw const FormatException('unexpected unread-count payload');
  }
}

const unreadCountPath = '/api/notifications/unread-count';

final unreadCountRepositoryProvider = Provider<UnreadCountRepository>((ref) {
  ref.watch(authControllerProvider);
  return UnreadCountRepository(ref.watch(apiClientProvider));
});

/// Number of unread notifications; 0 until the first answer. Resets when
/// the session changes (logout) because it watches the auth status.
class UnreadCountController extends Notifier<int> {
  bool _inFlight = false;

  @override
  int build() {
    ref.watch(authControllerProvider);
    return 0;
  }

  /// Re-reads the count. Failures keep the last known value (the badge is
  /// advisory); overlapping calls collapse into one request.
  Future<void> refresh() async {
    if (_inFlight) return;
    if (ref.read(authControllerProvider) != AuthStatus.signedIn) return;
    _inFlight = true;
    try {
      final count = await ref.read(unreadCountRepositoryProvider).fetch();
      state = count < 0 ? 0 : count;
    } on ApiFailure {
      // Keep the previous count.
    } on FormatException {
      // Keep the previous count.
    } finally {
      _inFlight = false;
    }
  }

  /// Instant local reset (optimistic "read all"); confirm with [refresh].
  void clearLocal() => state = 0;

  /// Instant local decrement (optimistic mark-read); confirm with [refresh].
  void decrementLocal([int n = 1]) => state = (state - n).clamp(0, 1 << 31);

  /// Puts back [n] after a failed mark-read.
  void restore([int n = 1]) => state = state + n;

  /// Instant local update after [n] notifications were read (#17/#18), then
  /// a confirming refresh.
  Future<void> markedRead([int n = 1]) async {
    state = (state - n).clamp(0, 1 << 31);
    await refresh();
  }
}

final unreadCountProvider = NotifierProvider<UnreadCountController, int>(
  UnreadCountController.new,
);
