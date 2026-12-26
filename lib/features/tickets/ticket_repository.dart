import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/paginated.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';

/// A user a ticket can be assigned to. Only an id and a display name; the
/// national code is never shown.
class AssigneeOption {
  const AssigneeOption({required this.id, required this.name});

  factory AssigneeOption.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as num).toInt();
    final name = (json['name'] ?? json['display_name'])?.toString().trim();
    return AssigneeOption(
      id: id,
      name: (name == null || name.isEmpty) ? 'کاربر #$id' : name,
    );
  }

  final int id;
  final String name;
}

/// All ticket and comment endpoints. Writes need the `tickets:write` token
/// ability and the matching permission; the server answers 403 otherwise.
class TicketRepository {
  TicketRepository(this._client);

  final ApiClient _client;

  /// `GET /api/tickets` (20 per page, newest first).
  Future<Paginated<Ticket>> list({
    int page = 1,
    TicketStatus? status,
    TicketPriority? priority,
    bool assignedToMe = false,
    String? search,
    int? unitId,
  }) => _client.getPage(
    '/api/tickets',
    Ticket.fromJson,
    query: {
      'page': page,
      'status': ?status?.value,
      'priority': ?priority?.value,
      if (assignedToMe) 'assigned_to_me': 1,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      'unit_id': ?unitId,
    },
    cache: true,
  );

  /// `GET /api/tickets/{id}`.
  Future<TicketDetail> get(int id) =>
      _client.getOne('/api/tickets/$id', TicketDetail.fromJson);

  /// Units a ticket may be sent to. Prefers `GET /api/tickets/target-units`
  /// (backend B3, #43); until it ships (404/403) falls back to
  /// `GET /api/units`, which only organization users may call, so a plain
  /// `user` gets the original failure and the form offers a manual unit id.
  Future<List<UnitRef>> targetUnits() async {
    try {
      return _units(
        await _client.getPage('/api/tickets/target-units', _unitJson),
      );
    } on ApiFailure catch (e) {
      if (e.kind != ApiFailureKind.notFound &&
          e.kind != ApiFailureKind.forbidden) {
        rethrow;
      }
      try {
        return _units(
          await _client.getPage(
            '/api/units',
            _unitJson,
            query: {'per_page': 100},
          ),
        );
      } on ApiFailure {
        throw e;
      }
    }
  }

  /// `GET /api/tickets/meta`. Any failure (old server, no permission, offline)
  /// yields [TicketMeta.empty], so callers use the built-in labels.
  Future<TicketMeta> meta() async {
    try {
      return await _client.getOne('/api/tickets/meta', TicketMeta.fromJson);
    } on ApiFailure catch (e) {
      if (e.kind == ApiFailureKind.unauthorized) rethrow;
      return TicketMeta.empty;
    }
  }

  static Map<String, dynamic> _unitJson(Map<String, dynamic> j) => j;

  List<UnitRef> _units(Paginated<Map<String, dynamic>> page) => [
    for (final j in page.items)
      if (j['is_active'] != false && j['can_receive_tickets'] != false)
        UnitRef.fromJson(j),
  ];

  /// `POST /api/tickets`.
  Future<TicketDetail> create({
    required String subject,
    required String content,
    required TicketPriority priority,
    required int unitId,
    DateTime? deadline,
  }) async => _detail(
    await _client.post(
      '/api/tickets',
      data: {
        'subject': subject,
        'content': content,
        'priority': priority.value,
        'unit_id': unitId,
        'deadline': ?deadline?.toUtc().toIso8601String(),
      },
    ),
  );

  /// `PUT /api/tickets/{id}`; only the given fields change.
  Future<TicketDetail> update(
    int id, {
    String? subject,
    String? content,
    TicketPriority? priority,
    DateTime? deadline,
  }) async => _detail(
    await _client.put(
      '/api/tickets/$id',
      data: {
        'subject': ?subject,
        'content': ?content,
        'priority': ?priority?.value,
        'deadline': ?deadline?.toUtc().toIso8601String(),
      },
    ),
  );

  /// `DELETE /api/tickets/{id}` (open tickets only).
  Future<void> delete(int id) async {
    await _client.delete('/api/tickets/$id');
  }

  /// `POST /api/tickets/{id}/assign`.
  Future<TicketDetail> assign(int id, {required int assigneeId}) async =>
      _detail(
        await _client.post(
          '/api/tickets/$id/assign',
          data: {'assignee_id': assigneeId},
        ),
      );

  /// `POST /api/tickets/{id}/reject` with an optional `reason` (max 500).
  Future<TicketDetail> reject(int id, {String? reason}) async => _detail(
    await _client.post(
      '/api/tickets/$id/reject',
      data: {if (reason != null && reason.isNotEmpty) 'reason': reason},
    ),
  );

  /// `POST /api/tickets/{id}/forward` to another unit, optional `note`.
  Future<TicketDetail> forward(
    int id, {
    required int unitId,
    String? note,
  }) async => _detail(
    await _client.post(
      '/api/tickets/$id/forward',
      data: {
        'unit_id': unitId,
        if (note != null && note.isNotEmpty) 'note': note,
      },
    ),
  );

  /// Users a ticket may be assigned to: `GET /api/tickets/{id}/assignees`
  /// (`{data: [{id, name}]}`, no pagination). An old server answers 404/403
  /// and the caller falls back to typing a user id.
  Future<List<AssigneeOption>> assignees(int id) async {
    final page = await _client.getPage<Map<String, dynamic>>(
      '/api/tickets/$id/assignees',
      (j) => j,
      query: {'per_page': 100},
    );
    return page.items.map(AssigneeOption.fromJson).toList();
  }

  /// `POST /api/tickets/{id}/accept` (assignee only).
  Future<TicketDetail> accept(int id) async =>
      _detail(await _client.post('/api/tickets/$id/accept'));

  /// `POST /api/tickets/{id}/complete` (assignee only, after accept).
  Future<TicketDetail> complete(int id) async =>
      _detail(await _client.post('/api/tickets/$id/complete'));

  /// `GET /api/tickets/{id}/comments`; [threaded] nests replies.
  Future<Paginated<TicketComment>> comments(
    int ticketId, {
    int page = 1,
    bool threaded = true,
  }) => _client.getPage(
    '/api/tickets/$ticketId/comments',
    TicketComment.fromJson,
    query: {'page': page, if (threaded) 'threaded': 1},
  );

  /// `POST /api/tickets/{id}/comments`.
  Future<TicketComment> addComment(
    int ticketId, {
    required String body,
    int? parentId,
  }) async => _comment(
    await _client.post(
      '/api/tickets/$ticketId/comments',
      data: {'body': body, 'parent_id': ?parentId},
    ),
  );

  /// `PUT /api/tickets/{id}/comments/{comment}`.
  Future<TicketComment> editComment(
    int ticketId,
    int commentId, {
    required String body,
  }) async => _comment(
    await _client.put(
      '/api/tickets/$ticketId/comments/$commentId',
      data: {'body': body},
    ),
  );

  /// `DELETE /api/tickets/{id}/comments/{comment}`.
  Future<void> deleteComment(int ticketId, int commentId) async {
    await _client.delete('/api/tickets/$ticketId/comments/$commentId');
  }

  /// `POST .../comments/{comment}/react`; [reaction] is one of
  /// [commentReactions].
  Future<void> react(int ticketId, int commentId, String reaction) async {
    await _client.post(
      '/api/tickets/$ticketId/comments/$commentId/react',
      data: {'reaction': reaction},
    );
  }

  /// `DELETE .../comments/{comment}/react`.
  Future<void> unreact(int ticketId, int commentId, String reaction) async {
    await _client.delete(
      '/api/tickets/$ticketId/comments/$commentId/react',
      data: {'reaction': reaction},
    );
  }

  /// `GET .../comments/{comment}/reactions`.
  Future<List<Reaction>> reactions(int ticketId, int commentId) async {
    final body = unwrapData(
      await _client.get('/api/tickets/$ticketId/comments/$commentId/reactions'),
    );
    final raw = body is Map<String, dynamic> ? body['data'] : body;
    return raw is List
        ? raw.whereType<Map<String, dynamic>>().map(Reaction.fromJson).toList()
        : const [];
  }

  /// `POST /api/tickets/{id}/attachments` (multipart, field `file`;
  /// backend B4, #44; response `{success, data: attachment}`, 201). The
  /// server allows 5 files of 5 MB per ticket and refuses closed tickets (422).
  Future<Attachment> uploadAttachment(
    int ticketId, {
    required String path,
    required String fileName,
    void Function(int sent, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(path, filename: fileName),
    });
    final body = await _client.postForm(
      '/api/tickets/$ticketId/attachments',
      form,
      onSendProgress: onProgress,
      cancelToken: cancelToken,
    );
    return Attachment.fromJson(_object(body));
  }

  TicketDetail _detail(Object? body) => TicketDetail.fromJson(_object(body));

  TicketComment _comment(Object? body) => TicketComment.fromJson(_object(body));

  /// Unwraps `{success, data}` / `{data}` to the inner object.
  Map<String, dynamic> _object(Object? body) {
    var cur = unwrapData(body);
    if (cur is Map<String, dynamic> && cur['data'] is Map<String, dynamic>) {
      cur = cur['data'];
    }
    return cur! as Map<String, dynamic>;
  }
}

final ticketRepositoryProvider = Provider<TicketRepository>(
  (ref) => TicketRepository(ref.watch(apiClientProvider)),
);
