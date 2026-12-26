import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/tickets/ticket_actions.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _json({String status = 'created', int? assignee = 9}) => {
  'id': 11,
  'ticket_code': 'TK-11',
  'subject': 'نصب نرم‌افزار',
  'content': 'متن',
  'priority': 'normal',
  'status': status,
  'status_name': 's',
  'user_id': 7,
  'unit_id': 3,
  'current_assignee_id': assignee,
};

TicketDetail _t({String status = 'created', int? assignee = 9}) =>
    TicketDetail.fromJson(_json(status: status, assignee: assignee));

const _all = Capabilities({
  Capability.ticketsRead,
  Capability.ticketsCreate,
  Capability.ticketsManage,
});
const _plain = Capabilities({Capability.ticketsRead, Capability.ticketsCreate});

void main() {
  group('availableTicketActions', () {
    List<TicketAction> run(TicketDetail t, int? me, Capabilities c) =>
        availableTicketActions(ticket: t, currentUserId: me, capabilities: c);

    test('assignee accepts a created ticket', () {
      expect(run(_t(), 9, _plain), [TicketAction.accept]);
    });

    test('assignee with manage also gets edit/assign/delete', () {
      expect(run(_t(status: 'forwarded'), 9, _all), [
        TicketAction.accept,
        TicketAction.assign,
        TicketAction.forward,
        TicketAction.reject,
        TicketAction.edit,
        TicketAction.delete,
      ]);
    });

    test('complete only after accepted, for the assignee', () {
      expect(
        run(_t(status: 'accepted'), 9, _all),
        contains(TicketAction.complete),
      );
      expect(
        run(_t(status: 'accepted'), 9, _all),
        isNot(contains(TicketAction.accept)),
      );
      expect(
        run(_t(status: 'accepted'), 5, _all),
        isNot(contains(TicketAction.complete)),
      );
      expect(run(_t(status: 'accepted'), 9, _plain), isEmpty);
    });

    test('someone else without manage sees nothing', () {
      expect(run(_t(), 5, _plain), isEmpty);
      expect(run(_t(), null, _plain), isEmpty);
    });

    test('closed tickets are immutable', () {
      expect(run(_t(status: 'completed'), 9, _all), isEmpty);
      expect(run(_t(status: 'rejected'), 9, _all), isEmpty);
    });

    test('unassigned ticket: manager may assign', () {
      expect(run(_t(assignee: null), 5, _all), [
        TicketAction.assign,
        TicketAction.forward,
        TicketAction.reject,
        TicketAction.edit,
        TicketAction.delete,
      ]);
    });
  });

  test('error messages are Persian', () {
    expect(
      ticketActionErrorMessage(
        const ApiFailure(
          kind: ApiFailureKind.forbidden,
          message: 'generic',
          serverMessage: 'Only the assigned user can accept this ticket.',
        ),
      ),
      'فقط مسئول تیکت می‌تواند آن را بپذیرد.',
    );
    expect(
      ticketActionErrorMessage(
        const ApiFailure(kind: ApiFailureKind.server, message: 'خطا'),
      ),
      'خطا',
    );
  });

  group('TicketActionsBar on the detail page', () {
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
        child: const MaterialApp(home: TicketDetailPage(ticketId: 11)),
      );
    }

    FakeApi server({String status = 'created'}) => FakeApi()
      ..on('GET', '/api/user', body: {'id': 9, 'n_code': '0000000000'})
      ..on('GET', '/api/tickets', body: {'data': <Object>[]})
      ..on('GET', '/api/todos', body: {'data': <Object>[]})
      ..on('GET', '/api/hardware', body: {'data': <Object>[]})
      ..on('GET', '/api/hr/stats', status: 403, body: {'message': 'x'})
      ..on('GET', '/api/gis/stats', status: 403, body: {'message': 'x'})
      ..on('GET', '/api/tickets/11', body: {'data': _json(status: status)});

    testWidgets('accept asks for confirmation then posts', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
      final api = server()
        ..on(
          'POST',
          '/api/tickets/11/accept',
          body: {'data': _json(status: 'accepted')},
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('action-accept')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('action-accept')));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.path.endsWith('/accept')), isEmpty);
      await tester.tap(find.byKey(const ValueKey('confirm-action')));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.path.endsWith('/accept')).length, 1);
    });

    testWidgets('server 422 is shown in Persian', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
      final api = server()
        ..on(
          'POST',
          '/api/tickets/11/accept',
          status: 422,
          body: {
            'message': 'Only created or forwarded tickets can be accepted.',
          },
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-accept')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-action')));
      await tester.pumpAndSettle();
      expect(
        find.text('فقط تیکتِ ایجادشده یا ارجاع‌شده قابل پذیرش است.'),
        findsOneWidget,
      );
    });

    testWidgets('assign falls back to a manual user id', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
      final api = server()
        ..on(
          'POST',
          '/api/tickets/11/assign',
          body: {'data': _json(status: 'forwarded', assignee: 12)},
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-assign')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('assignee-manual')),
        '12',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('assignee-ok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-action')));
      await tester.pumpAndSettle();
      expect(api.requests.where((r) => r.path.endsWith('/assign')).length, 1);
    });

    testWidgets('assign picks from /assignees', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
      final api = server()
        ..on(
          'GET',
          '/api/tickets/11/assignees',
          body: {
            'data': [
              {'id': 12, 'name': 'علی رضایی'},
              {'id': 13, 'name': 'سارا کریمی'},
            ],
          },
        )
        ..on(
          'POST',
          '/api/tickets/11/assign',
          body: {'data': _json(status: 'forwarded', assignee: 13)},
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-assign')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('assignee-13')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('assignee-ok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-action')));
      await tester.pumpAndSettle();
      final post = api.requests.singleWhere((r) => r.path.endsWith('/assign'));
      expect(post.data, {'assignee_id': 13});
    });

    testWidgets('reject sends the reason', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
      final api = server()
        ..on(
          'POST',
          '/api/tickets/11/reject',
          body: {
            'success': true,
            'data': _json(status: 'rejected'),
          },
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-reject')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('reject-reason')),
        'تکراری',
      );
      await tester.tap(find.byKey(const ValueKey('reject-ok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-action')));
      await tester.pumpAndSettle();
      final post = api.requests.singleWhere((r) => r.path.endsWith('/reject'));
      expect(post.data, {'reason': 'تکراری'});
    });

    testWidgets('forward picks a target unit', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      addTearDown(tester.view.reset);
      final api = server()
        ..on(
          'GET',
          '/api/tickets/target-units',
          body: {
            'data': [
              {'id': 5, 'name': 'فناوری اطلاعات'},
            ],
          },
        )
        ..on(
          'POST',
          '/api/tickets/11/forward',
          body: {
            'success': true,
            'data': _json(status: 'forwarded'),
          },
        );
      await tester.pumpWidget(app(api));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('action-forward')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('forward-unit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فناوری اطلاعات').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('forward-ok')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-action')));
      await tester.pumpAndSettle();
      final post = api.requests.singleWhere((r) => r.path.endsWith('/forward'));
      expect(post.data, {'unit_id': 5});
    });
  });
}
