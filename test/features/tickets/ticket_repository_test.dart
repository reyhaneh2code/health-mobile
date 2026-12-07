import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';

import '../../support/fake_api.dart';
import '../../support/fixtures.dart';

void main() {
  test('list parses tickets, enums and pagination', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/tickets', body: fixture('tickets_page'));
    final page = await TicketRepository(f.client)
        .list(status: TicketStatus.created, assignedToMe: true);
    expect(page.items, hasLength(2));
    expect(page.hasMore, isTrue);
    final first = page.items.first;
    expect(first.status, TicketStatus.created);
    expect(first.priority, TicketPriority.urgent);
    expect(first.statusName, 'ایجاد شده');
    expect(first.deadline, isNotNull);
    expect(first.unit?.name, 'مرکز بهداشت');
    expect(page.items.last.assignee?.id, 9);
    final q = f.api.requests.single.query;
    expect(q['status'], 'created');
    expect(q['assigned_to_me'], 1);
  });

  test('status groups and unknown values', () {
    expect(TicketStatus.accepted.isOpen, isTrue);
    expect(TicketStatus.completed.isClosed, isTrue);
    expect(TicketStatus.rejected.isClosed, isTrue);
    expect(TicketStatus.tryParse('weird'), isNull);
    expect(TicketPriority.tryParse('normal'), TicketPriority.normal);
  });

  test('detail parses content, attachments and activities', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/tickets/11', body: fixture('ticket_detail'));
    final t = await TicketRepository(f.client).get(11);
    expect(t.content, contains('نرم‌افزار'));
    expect(t.attachments.single.fileName, 'screen.png');
    expect(t.attachments.single.fileSize, 20480);
    expect(t.activities, hasLength(1));
    expect(t.status, TicketStatus.accepted);
  });

  test('comments parse threads, reactions and system lines', () async {
    final f = makeFakeClient();
    f.api.on(
      'GET',
      '/api/tickets/11/comments',
      body: fixture('ticket_comments'),
    );
    final page = await TicketRepository(f.client).comments(11);
    expect(f.api.requests.single.query['threaded'], 1);
    final c = page.items.first;
    expect(c.children.single.body, 'ممنون');
    expect(c.reactionCounts, {'+1': 1, 'heart': 1});
    expect(page.items.last.isSystem, isTrue);
    expect(page.items.last.systemEvent, 'accepted');
  });

  test('write endpoints unwrap {success,data} and send bodies', () async {
    final f = makeFakeClient();
    final detail = (fixture('ticket_detail')! as Map)['data'];
    f.api
      ..on('POST', '/api/tickets', status: 201, body: {'data': detail})
      ..on('POST', '/api/tickets/11/accept', body: {'data': detail})
      ..on(
        'POST',
        '/api/tickets/11/comments',
        status: 201,
        body: {
          'success': true,
          'data': {
            'id': 40,
            'ticket_id': 11,
            'user_id': 7,
            'body': 'سلام',
            'is_system': false,
          },
        },
      );
    final repo = TicketRepository(f.client);
    final created = await repo.create(
      subject: 's',
      content: 'c',
      priority: TicketPriority.low,
      unitId: 3,
    );
    expect(created.id, 11);
    expect((await repo.accept(11)).id, 11);
    final c = await repo.addComment(11, body: 'سلام', parentId: 30);
    expect(c.id, 40);
    expect(c.body, 'سلام');
  });
}
