import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/profile/profile_page.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Server limit of a thread (`TicketCommentController`): root = depth 1.
const maxCommentDepth = 3;

/// Server limit of a comment body.
const maxCommentLength = 10000;

/// The author may edit within this window (`TicketComment::canBeEditedBy`).
const commentEditWindow = Duration(minutes: 15);

/// Emoji shown for each server reaction key.
const reactionEmoji = {
  '+1': '👍',
  '-1': '👎',
  'heart': '❤️',
  'tada': '🎉',
  'rocket': '🚀',
  'eyes': '👀',
};

/// Whether "reply" is offered on a comment at [depth] (root = 1).
bool canReplyAtDepth(int depth) => depth < maxCommentDepth;

/// The `parent_id` a reply to [comment] (at [depth]) is posted with.
///
/// The API only returns one level of `children`, so a reply to a reply is
/// attached to the root of the thread; a deeper chain would exist on the
/// server yet never show up in the app.
int replyParentId(TicketComment comment, int depth, int rootId) =>
    depth <= 1 ? comment.id : rootId;

/// Edit: the author, human comments only, within [commentEditWindow].
bool canEditComment(TicketComment c, int? me, DateTime now) {
  if (c.isSystem || me == null || c.userId != me) return false;
  final at = c.createdAt;
  return at != null && now.difference(at) <= commentEditWindow;
}

/// Delete: the author, or `manage_unit_tickets`.
bool canDeleteComment(TicketComment c, int? me, Capabilities caps) =>
    !c.isSystem &&
    ((me != null && c.userId == me) || caps.can(Capability.ticketsManage));

/// Persian text for a failed comment call.
String commentErrorMessage(Object error) {
  if (error is ApiFailure) {
    switch (error.serverMessage) {
      case 'Cannot edit this comment.':
        return 'ویرایش فقط تا ۱۵ دقیقه بعد از ارسال و برای نویسنده ممکن است.';
      case 'Cannot delete this comment.':
        return 'اجازه حذف این نظر را ندارید.';
      case 'Maximum thread depth reached (3).':
        return 'عمق گفت‌وگو به حداکثر رسیده است.';
      case 'Comment not accessible.' || 'Ticket not accessible.':
        return 'به این نظر دسترسی ندارید.';
    }
    final field = error.fieldErrors.values.firstOrNull?.firstOrNull;
    return field ?? error.message;
  }
  return 'خطای نامشخص رخ داد.';
}

/// Comment thread of one ticket: list, composer, edit/delete, reactions.
class CommentsSection extends ConsumerStatefulWidget {
  const CommentsSection({required this.ticketId, super.key});

  final int ticketId;

  @override
  ConsumerState<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<CommentsSection> {
  final _controller = TextEditingController();
  List<TicketComment> _items = const [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _sending = false;
  ApiFailure? _error;
  TicketComment? _replyTo;
  int _replyParent = 0;

  TicketRepository get _repo => ref.read(ticketRepositoryProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load(1));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load(int page) async {
    try {
      final p = await _repo.comments(widget.ticketId, page: page);
      if (!mounted) return;
      setState(() {
        final known = page == 1 ? <int>{} : _items.map((e) => e.id).toSet();
        _items = [
          if (page > 1) ..._items,
          ...p.items.where((e) => !known.contains(e.id)),
        ];
        _page = page;
        _hasMore = p.hasMore;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiFailure catch (e) {
      if (!mounted) return;
      if (page == 1 && _items.isNotEmpty) {
        _snack(commentErrorMessage(e));
      }
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = (page == 1 && _items.isEmpty) ? e : _error;
      });
      if (page > 1) _snack(commentErrorMessage(e));
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    await _load(_page + 1);
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _repo.addComment(
        widget.ticketId,
        body: text,
        parentId: _replyTo == null ? null : _replyParent,
      );
      if (!mounted) return;
      _controller.clear();
      setState(() {
        _replyTo = null;
        _sending = false;
      });
      await _load(1);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack(commentErrorMessage(e));
    }
  }

  Future<void> _edit(TicketComment c) async {
    final text = TextEditingController(text: c.body);
    final body = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ویرایش نظر'),
        content: TextField(
          key: const ValueKey('comment-edit-field'),
          controller: text,
          autofocus: true,
          maxLines: 5,
          minLines: 2,
          inputFormatters: [LengthLimitingTextInputFormatter(maxCommentLength)],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('انصراف'),
          ),
          FilledButton(
            key: const ValueKey('comment-edit-ok'),
            onPressed: () => Navigator.pop(ctx, text.text.trim()),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    text.dispose();
    if (body == null || body.isEmpty || body == c.body) return;
    try {
      await _repo.editComment(widget.ticketId, c.id, body: body);
      if (!mounted) return;
      _snack('نظر ویرایش شد.');
      await _load(1);
    } on ApiFailure catch (e) {
      _snack(commentErrorMessage(e));
    }
  }

  Future<void> _delete(TicketComment c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف نظر'),
        content: const Text('این نظر و پاسخ‌های آن حذف می‌شود. ادامه می‌دهید؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            key: const ValueKey('comment-delete-ok'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.deleteComment(widget.ticketId, c.id);
      if (!mounted) return;
      _snack('نظر حذف شد.');
      await _load(1);
    } on ApiFailure catch (e) {
      _snack(commentErrorMessage(e));
    }
  }

  List<TicketComment> _mapTree(
    List<TicketComment> list,
    TicketComment Function(TicketComment) f,
  ) => [for (final c in list) f(c).copyWith(children: _mapTree(c.children, f))];

  /// Toggles [key] for the current user: updates the screen at once, calls
  /// the server, and rolls back with a message when it fails.
  Future<void> _toggleReaction(TicketComment c, String key, int me) async {
    final mine = c.reactions.any((r) => r.userId == me && r.reaction == key);
    final before = _items;
    setState(() {
      _items = _mapTree(
        _items,
        (x) => x.id != c.id
            ? x
            : x.copyWith(
                reactions: [
                  ...x.reactions.where(
                    (r) => !(r.userId == me && r.reaction == key),
                  ),
                  if (!mine)
                    Reaction(commentId: c.id, userId: me, reaction: key),
                ],
              ),
      );
    });
    try {
      if (mine) {
        await _repo.unreact(widget.ticketId, c.id, key);
      } else {
        await _repo.react(widget.ticketId, c.id, key);
      }
    } on ApiFailure catch (e) {
      if (!mounted) return;
      setState(() => _items = before);
      _snack(commentErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = ref.watch(userProfileProvider).value?.id;
    final caps = ref.watch(currentCapabilitiesProvider);
    final replyTo = _replyTo;
    final replyLabel = replyTo == null
        ? ''
        : ticketUserLabel(replyTo.user, replyTo.userId);
    return Column(
      key: const ValueKey('comments-slot'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Column(
            children: [
              Text(commentErrorMessage(_error!)),
              TextButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  unawaited(_load(1));
                },
                child: const Text('تلاش دوباره'),
              ),
            ],
          )
        else if (_items.isEmpty)
          Text('هنوز نظری ثبت نشده است.', style: theme.textTheme.bodySmall)
        else
          for (final c in _items)
            _CommentNode(
              comment: c,
              depth: 1,
              rootId: c.id,
              me: me,
              caps: caps,
              onReply: (target, depth) => setState(() {
                _replyTo = target;
                _replyParent = replyParentId(target, depth, c.id);
              }),
              onEdit: _edit,
              onDelete: _delete,
              onReact: (target, key) {
                if (me != null) unawaited(_toggleReaction(target, key, me));
              },
            ),
        if (_hasMore)
          Center(
            child: TextButton(
              key: const ValueKey('comments-more'),
              onPressed: _loadingMore ? null : () => unawaited(_loadMore()),
              child: Text(_loadingMore ? 'در حال بارگذاری…' : 'نظرهای بیشتر'),
            ),
          ),
        const SizedBox(height: 8),
        if (_replyTo != null)
          Container(
            key: const ValueKey('reply-banner'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'پاسخ به $replyLabel',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  key: const ValueKey('reply-cancel'),
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _replyTo = null),
                ),
              ],
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('comment-field'),
                controller: _controller,
                minLines: 1,
                maxLines: 5,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(maxCommentLength),
                ],
                decoration: const InputDecoration(
                  hintText: 'نظر خود را بنویسید…',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const ValueKey('comment-send'),
              onPressed: _sending ? null : () => unawaited(_send()),
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }
}

class _CommentNode extends StatelessWidget {
  const _CommentNode({
    required this.comment,
    required this.depth,
    required this.rootId,
    required this.me,
    required this.caps,
    required this.onReply,
    required this.onEdit,
    required this.onDelete,
    required this.onReact,
  });

  final TicketComment comment;
  final int depth;
  final int rootId;
  final int? me;
  final Capabilities caps;
  final void Function(TicketComment, int) onReply;
  final void Function(TicketComment) onEdit;
  final void Function(TicketComment) onDelete;
  final void Function(TicketComment, String) onReact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = comment;
    if (c.isSystem) {
      return Padding(
        key: ValueKey('comment-${c.id}'),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Text(
            c.body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      );
    }
    final counts = c.reactionCounts;
    final canEdit = canEditComment(c, me, DateTime.now());
    final canDelete = canDeleteComment(c, me, caps);
    final mine = c.userId == me;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: (depth - 1) * 20.0,
        top: 6,
        bottom: 6,
      ),
      child: Column(
        key: ValueKey('comment-${c.id}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (mine) 'شما' else ticketUserLabel(c.user, c.userId),
                      if (c.createdAt != null)
                        JalaliFormat.dateTime(c.createdAt!),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(c.body, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final key in commentReactions)
                        _ReactionChip(
                          key: ValueKey('react-${c.id}-$key'),
                          emoji: reactionEmoji[key] ?? key,
                          count: counts[key] ?? 0,
                          selected: c.reactions.any(
                            (r) => r.userId == me && r.reaction == key,
                          ),
                          onTap: () => onReact(c, key),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      if (canReplyAtDepth(depth))
                        TextButton(
                          key: ValueKey('reply-${c.id}'),
                          onPressed: () => onReply(c, depth),
                          child: const Text('پاسخ'),
                        ),
                      if (canEdit)
                        TextButton(
                          key: ValueKey('edit-${c.id}'),
                          onPressed: () => onEdit(c),
                          child: const Text('ویرایش'),
                        ),
                      if (canDelete)
                        TextButton(
                          key: ValueKey('delete-${c.id}'),
                          onPressed: () => onDelete(c),
                          child: const Text('حذف'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          for (final child in c.children)
            _CommentNode(
              comment: child,
              depth: depth + 1,
              rootId: rootId,
              me: me,
              caps: caps,
              onReply: onReply,
              onEdit: onEdit,
              onDelete: onDelete,
              onReact: onReact,
            ),
        ],
      ),
    );
  }
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.emoji,
    required this.count,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String emoji;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      visualDensity: VisualDensity.compact,
      selected: selected,
      label: Text(count == 0 ? emoji : '$emoji ${Digits.toPersian('$count')}'),
      onSelected: (_) => onTap(),
    );
  }
}
