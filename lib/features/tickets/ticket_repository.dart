import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/paginated.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';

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
  }) => _client.getPage(
    '/api/tickets',
    Ticket.fromJson,
    query: {
      'page': page,
      'status': ?status?.value,
      'priority': ?priority?.value,
      if (assignedToMe) 'assigned_to_me': 1,
    },
  );

  /// `GET /api/tickets/{id}`.
  Future<TicketDetail> get(int id) =>
      _client.getOne('/api/tickets/$id', TicketDetail.fromJson);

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
