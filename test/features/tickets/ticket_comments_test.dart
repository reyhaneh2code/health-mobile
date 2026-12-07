import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/tickets/ticket_comments.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/fixtures.dart';
import '../../support/test_container.dart';

TicketComment _c({
  int id = 1,
  int userId = 7,
  bool system = false,
  DateTime? at,
}) => TicketComment(
  id: id,
  ticketId: 11,
  userId: userId,
  body: 'x',
  isSystem: system,
  createdAt: at,
);

void main() {
  group('rules', () {
    final now = DateTime(2026, 12, 7, 12);
    test('edit: author within 15 minutes only', () {
      expect(
        canEditComment(
          _c(at: now.subtract(const Duration(minutes: 14))),
          7,
          now,
        ),
        isTrue,
      );
      expect(
        canEditComment(
          _c(at: now.subtract(const Duration(minutes: 16))),
          7,
          now,
        ),
        isFalse,
      );
      expect(canEditComment(_c(at: now), 9, now), isFalse);
      expect(canEditComment(_c(at: now, system: true), 7, now), isFalse);
    });

    test('delete: author or manager', () {
      const plain = Capabilities({Capability.ticketsRead});
      const manager = Capabilities({Capability.ticketsManage});
      expect(canDeleteComment(_c(), 7, plain), isTrue);
      expect(canDeleteComment(_c(), 9, plain), isFalse);
      expect(canDeleteComment(_c(), 9, manager), isTrue);
      expect(canDeleteComment(_c(system: true), 7, manager), isFalse);
    });

    test(
      'reply is disabled at the last depth; deep replies go to the root',
      () {
        expect(canReplyAtDepth(1), isTrue);
        expect(canReplyAtDepth(2), isTrue);
        expect(canReplyAtDepth(3), isFalse);
        expect(replyParentId(_c(id: 30), 1, 30), 30);
        expect(replyParentId(_c(id: 31), 2, 30), 30);
      },
    );

    test('error messages are Persian', () {
      expect(
        commentErrorMessage(
          const ApiFailure(
            kind: ApiFailureKind.forbidden,
            message: 'g',
            serverMessage: 'Cannot edit this comment.',
          ),
        ),
        contains('۱۵ دقیقه'),
      );
    });
  });

  group('CommentsSection', () {
    Widget app(FakeApi api) {
      final store = MemoryTokenStore('t');
      final c = ProviderContainer(
        overrides: [
          ...testOverrides(store: store),
          apiClientProvider.overrideWithValue(
            makeFakeClientWith(api, store).client,
          ),
        ],
      );
      addTearDown(c.dispose);
      return UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: CommentsSection(ticketId: 11)),
          ),
        ),
      );
    }

    FakeApi server() => FakeApi()
      ..on('GET', '/api/user', body: {'id': 7, 'n_code': '0000000000'})
      ..on('GET', '/api/tickets', body: {'data': <Object>[]})
      ..on('GET', '/api/todos', body: {'data': <Object>[]})
      ..on('GET', '/api/hardware', body: {'data': <Object>[]})
      ..on('GET', '/api/hr/stats', status: 403, body: {'message': 'x'})
      ..on('GET', '/api/gis/stats', status: 403, body: {'message': 'x'})
      ..on('GET', '/api/tickets/11/comments', body: fixture('ticket_comments'));

    void bigView(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
    }

    testWidgets('shows thread, replies and the system line', (tester) async {
      bigView(tester);
      await tester.pumpWidget(app(server()));
      await tester.pumpAndSettle();
      expect(find.text('در حال بررسی هستم @7'), findsOneWidget);
      expect(find.text('ممنون'), findsOneWidget);
      expect(find.text('تیکت پذیرفته شد'), findsOneWidget);
      // Reaction counts, no reply button on the system line.
      expect(find.byKey(const ValueKey('reply-29')), findsNothing);
      expect(find.byKey(const ValueKey('react-30-+1')), findsOneWidget);
    });

    testWidgets('posts a reply with parent_id and reloads', (tester) async {
      bigView(tester);
      final api = server()
        ..on(
          'POST',
          '/api/tickets/11/comments',
          status: 201,
          body: {
            'success': true,
            'data': {
              'id': 40,
              'ticket_id': 11,
              'parent_id': 30,
              'user_id': 7,
              'body': 'پاسخ',
            },
          },
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reply-30')));
      await tester.pump();
      expect(find.byKey(const ValueKey('reply-banner')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('comment-field')),
        'پاسخ',
      );
      await tester.tap(find.byKey(const ValueKey('comment-send')));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.method == 'POST').length, 1);
      expect(
        api.requests
            .where(
              (r) => r.path == '/api/tickets/11/comments' && r.method == 'GET',
            )
            .length,
        2,
      );
      expect(find.byKey(const ValueKey('reply-banner')), findsNothing);
    });

    testWidgets('reaction toggles optimistically and rolls back on error', (
      tester,
    ) async {
      bigView(tester);
      final api = server()
        ..on(
          'POST',
          '/api/tickets/11/comments/30/react',
          status: 403,
          body: {'message': 'Comment not accessible.'},
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      // user 7 already reacted +1 on comment 30 -> count ۱
      expect(find.text('👍 ۱'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('react-30-rocket')));
      await tester.pumpAndSettle();
      // rolled back, and the error is shown
      expect(find.text('🚀'), findsWidgets);
      expect(find.text('به این نظر دسترسی ندارید.'), findsOneWidget);
    });

    testWidgets('delete asks for confirmation then calls the API', (
      tester,
    ) async {
      bigView(tester);
      final api = server()
        ..on('DELETE', '/api/tickets/11/comments/31', body: {'success': true});
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      // comment 31 belongs to user 7 (the signed-in user)
      await tester.tap(find.byKey(const ValueKey('delete-31')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('comment-delete-ok')));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.method == 'DELETE').length, 1);
    });
  });
}
