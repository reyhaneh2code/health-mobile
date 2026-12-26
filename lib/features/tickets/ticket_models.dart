/// Ticket status as the server's canonical vocabulary (`Ticket::STATUSES`).
enum TicketStatus {
  created('created'),
  forwarded('forwarded'),
  accepted('accepted'),
  completed('completed'),
  rejected('rejected');

  const TicketStatus(this.value);

  final String value;

  /// Open tickets: `created`, `forwarded`, `accepted`.
  bool get isOpen => !isClosed;

  /// Closed tickets: `completed`, `rejected`.
  bool get isClosed => this == completed || this == rejected;

  /// Null for an unknown value so a new server status never crashes the app.
  static TicketStatus? tryParse(String? value) {
    for (final s in values) {
      if (s.value == value) return s;
    }
    return null;
  }
}

/// Ticket priority (`Ticket::PRIORITIES`); labels match the server's
/// `Ticket::PRIORITY_LABELS`.
enum TicketPriority {
  low('low', 'کم‌اهمیت'),
  normal('normal', 'عادی'),
  urgent('urgent', 'فوری');

  const TicketPriority(this.value, this.label);

  final String value;
  final String label;

  static TicketPriority? tryParse(String? value) {
    for (final p in values) {
      if (p.value == value) return p;
    }
    return null;
  }
}

/// `GET /api/tickets/meta`: server-owned labels for priorities and statuses.
/// Keys are the canonical values; a missing key falls back to the built-in
/// label so an old server (or a failed request) never breaks the form.
class TicketMeta {
  const TicketMeta({this.priorities = const {}, this.statuses = const {}});

  factory TicketMeta.fromJson(Map<String, dynamic> json) => TicketMeta(
    priorities: _labels(json['priorities']),
    statuses: _labels(json['statuses']),
  );

  static const empty = TicketMeta();

  final Map<String, String> priorities;
  final Map<String, String> statuses;

  String priorityLabel(TicketPriority p) => priorities[p.value] ?? p.label;

  static Map<String, String> _labels(Object? raw) => {
    if (raw is List)
      for (final o in raw)
        if (o is Map && o['value'] is String && o['label'] is String)
          o['value'] as String: o['label'] as String,
  };
}

/// Reactions accepted by the server (`+1,-1,heart,tada,rocket,eyes`).
const commentReactions = ['+1', '-1', 'heart', 'tada', 'rocket', 'eyes'];

/// `{id, name}` of a unit.
class UnitRef {
  const UnitRef({required this.id, required this.name});

  factory UnitRef.fromJson(Map<String, dynamic> json) =>
      UnitRef(id: _int(json['id']), name: (json['name'] as String?) ?? '');

  final int id;
  final String name;
}

/// A ticket actor (`TicketActorResource`: author, assignee, commenter).
class UserRef {
  const UserRef({
    required this.id,
    required this.nCode,
    this.name,
    this.isActive = true,
  });

  factory UserRef.fromJson(Map<String, dynamic> json) => UserRef(
    id: _int(json['id']),
    nCode: (json['n_code'] as String?) ?? '',
    name: json['name'] as String?,
    isActive: json['is_active'] != false,
  );

  final int id;
  final String nCode;

  /// Display name from the person record; null when the server has none.
  final String? name;

  /// False for a soft-deleted account (still shown with its name).
  final bool isActive;
}

/// A ticket in the list (`TicketResource`).
class Ticket {
  const Ticket({
    required this.id,
    required this.ticketCode,
    required this.subject,
    required this.priorityValue,
    required this.statusValue,
    required this.statusName,
    required this.unitId,
    this.userId,
    this.currentAssigneeId,
    this.deadline,
    this.acceptedAt,
    this.completedAt,
    this.createdAt,
    this.updatedAt,
    this.unit,
    this.user,
    this.assignee,
    this.attachments = const [],
  });

  factory Ticket.fromJson(Map<String, dynamic> json) => Ticket(
    id: _int(json['id']),
    ticketCode: (json['ticket_code'] as String?) ?? '',
    subject: (json['subject'] as String?) ?? '',
    priorityValue: (json['priority'] as String?) ?? '',
    statusValue: (json['status'] as String?) ?? '',
    statusName: (json['status_name'] as String?) ?? '',
    userId: json['user_id'] == null ? null : _int(json['user_id']),
    unitId: _int(json['unit_id']),
    currentAssigneeId: json['current_assignee_id'] == null
        ? null
        : _int(json['current_assignee_id']),
    deadline: _date(json['deadline']),
    acceptedAt: _date(json['accepted_at']),
    completedAt: _date(json['completed_at']),
    createdAt: _date(json['created_at']),
    updatedAt: _date(json['updated_at']),
    unit: _obj(json['unit'], UnitRef.fromJson),
    user: _obj(json['user'], UserRef.fromJson),
    assignee: _obj(json['assignee'], UserRef.fromJson),
    attachments: _list(json['attachments'], Attachment.fromJson),
  );

  final int id;
  final String ticketCode;
  final String subject;
  final String priorityValue;
  final String statusValue;

  /// Persian label from the server (`status_name`).
  final String statusName;

  /// Author's id; null once the author account is gone (contract: nullable).
  final int? userId;
  final int unitId;
  final int? currentAssigneeId;
  final DateTime? deadline;
  final DateTime? acceptedAt;
  final DateTime? completedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final UnitRef? unit;
  final UserRef? user;
  final UserRef? assignee;
  final List<Attachment> attachments;

  TicketStatus? get status => TicketStatus.tryParse(statusValue);
  TicketPriority? get priority => TicketPriority.tryParse(priorityValue);
}

/// A single ticket (`TicketDetailResource`): the list shape plus `content`
/// and `activities`.
class TicketDetail extends Ticket {
  const TicketDetail({
    required super.id,
    required super.ticketCode,
    required super.subject,
    required super.priorityValue,
    required super.statusValue,
    required super.statusName,
    required super.unitId,
    required this.content,
    super.userId,
    super.currentAssigneeId,
    super.deadline,
    super.acceptedAt,
    super.completedAt,
    super.createdAt,
    super.updatedAt,
    super.unit,
    super.user,
    super.assignee,
    super.attachments,
    this.activities = const [],
  });

  factory TicketDetail.fromJson(Map<String, dynamic> json) {
    final base = Ticket.fromJson(json);
    return TicketDetail(
      id: base.id,
      ticketCode: base.ticketCode,
      subject: base.subject,
      priorityValue: base.priorityValue,
      statusValue: base.statusValue,
      statusName: base.statusName,
      userId: base.userId,
      unitId: base.unitId,
      content: (json['content'] as String?) ?? '',
      currentAssigneeId: base.currentAssigneeId,
      deadline: base.deadline,
      acceptedAt: base.acceptedAt,
      completedAt: base.completedAt,
      createdAt: base.createdAt,
      updatedAt: base.updatedAt,
      unit: base.unit,
      user: base.user,
      assignee: base.assignee,
      attachments: base.attachments,
      activities: _list(json['activities'], TicketActivity.fromJson),
    );
  }

  final String content;

  /// Activity timeline (`task_activities` rows), oldest first as stored.
  final List<TicketActivity> activities;
}

/// One row of a ticket's activity timeline. Only [id] and [action] are
/// guaranteed; the rest is read defensively.
class TicketActivity {
  const TicketActivity({
    required this.id,
    required this.action,
    this.description,
    this.userId,
    this.createdAt,
    this.user,
  });

  factory TicketActivity.fromJson(Map<String, dynamic> json) => TicketActivity(
    id: _int(json['id']),
    action: (json['action'] as String?) ?? '',
    description: json['description'] as String?,
    userId: json['user_id'] == null ? null : _int(json['user_id']),
    createdAt: _date(json['created_at']),
    user: _obj(json['user'], UserRef.fromJson),
  );

  final int id;
  final String action;

  /// The actor, when the server embeds it (`TaskActivityResource.user`).
  final UserRef? user;
  final String? description;
  final int? userId;
  final DateTime? createdAt;

  /// Persian label of [action]; unknown actions fall back to the raw value.
  String get actionLabel => switch (action) {
    'created' => 'ایجاد شد',
    'forwarded' || 'assigned' => 'ارجاع شد',
    'accepted' => 'پذیرفته شد',
    'completed' => 'انجام شد',
    'rejected' => 'رد شد',
    '' => 'فعالیت',
    _ => action,
  };
}

/// `AttachmentResource`: `url` is the only supported download reference.
class Attachment {
  const Attachment({
    required this.id,
    required this.fileName,
    required this.fileSize,
    required this.url,
    this.ticketId,
    this.userId,
    this.activityId,
    this.createdAt,
  });

  factory Attachment.fromJson(Map<String, dynamic> json) => Attachment(
    id: _int(json['id']),
    ticketId: json['ticket_id'] == null ? null : _int(json['ticket_id']),
    userId: json['user_id'] == null ? null : _int(json['user_id']),
    fileName: (json['file_name'] as String?) ?? '',
    fileSize: json['file_size'] == null ? 0 : _int(json['file_size']),
    activityId: json['activity_id'] == null ? null : _int(json['activity_id']),
    createdAt: _date(json['created_at']),
    url: (json['url'] as String?) ?? '',
  );

  final int id;
  final int? ticketId;
  final int? userId;
  final String fileName;
  final int fileSize;
  final int? activityId;
  final DateTime? createdAt;
  final String url;
}

/// One user's reaction on a comment.
class Reaction {
  const Reaction({
    required this.commentId,
    required this.userId,
    required this.reaction,
  });

  factory Reaction.fromJson(Map<String, dynamic> json) => Reaction(
    commentId: _int(json['comment_id']),
    userId: _int(json['user_id']),
    reaction: (json['reaction'] as String?) ?? '',
  );

  final int commentId;
  final int userId;
  final String reaction;
}

/// A ticket comment (or a system event line when [isSystem]).
class TicketComment {
  const TicketComment({
    required this.id,
    required this.ticketId,
    required this.userId,
    required this.body,
    required this.isSystem,
    this.parentId,
    this.systemEvent,
    this.createdAt,
    this.updatedAt,
    this.user,
    this.reactions = const [],
    this.children = const [],
  });

  factory TicketComment.fromJson(Map<String, dynamic> json) => TicketComment(
    id: _int(json['id']),
    ticketId: _int(json['ticket_id']),
    parentId: json['parent_id'] == null ? null : _int(json['parent_id']),
    userId: _int(json['user_id']),
    body: (json['body'] as String?) ?? '',
    isSystem: json['is_system'] == true || json['is_system'] == 1,
    systemEvent: json['system_event'] as String?,
    createdAt: _date(json['created_at']),
    updatedAt: _date(json['updated_at']),
    user: _obj(json['user'], UserRef.fromJson),
    reactions: _list(json['reactions'], Reaction.fromJson),
    children: _list(json['children'], TicketComment.fromJson),
  );

  final int id;
  final int ticketId;
  final int? parentId;
  final int userId;
  final String body;
  final bool isSystem;
  final String? systemEvent;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final UserRef? user;
  final List<Reaction> reactions;

  /// Replies; only filled with `threaded=1` (max 10 per comment).
  final List<TicketComment> children;

  /// A copy with a new reaction list (local, optimistic updates).
  TicketComment copyWith({
    List<Reaction>? reactions,
    List<TicketComment>? children,
    String? body,
  }) => TicketComment(
    id: id,
    ticketId: ticketId,
    parentId: parentId,
    userId: userId,
    body: body ?? this.body,
    isSystem: isSystem,
    systemEvent: systemEvent,
    createdAt: createdAt,
    updatedAt: updatedAt,
    user: user,
    reactions: reactions ?? this.reactions,
    children: children ?? this.children,
  );

  /// Reaction counts by emoji key.
  Map<String, int> get reactionCounts {
    final out = <String, int>{};
    for (final r in reactions) {
      out[r.reaction] = (out[r.reaction] ?? 0) + 1;
    }
    return out;
  }
}

int _int(Object? v) =>
    v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

T? _obj<T>(Object? v, T Function(Map<String, dynamic>) parse) =>
    v is Map<String, dynamic> ? parse(v) : null;

List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) parse) =>
    v is List ? v.whereType<Map<String, dynamic>>().map(parse).toList() : [];
