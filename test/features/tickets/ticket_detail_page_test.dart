import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _detail() => {
  'data': {
    'id': 11,
    'ticket_code': 'TK-11',
    'subject': 'نصب نرم‌افزار',
    'content': 'متن کامل تیکت',
    'priority': 'urgent',
    'status': 'accepted',
    'status_name': 'در حال پیگیری',
    'user_id': 7,
    'unit_id': 3,
    'current_assignee_id': 9,
    'deadline': '2030-01-01T10:00:00Z',
    'created_at': '2026-12-03T10:00:00Z',
    'unit': {'id': 3, 'name': 'مرکز بهداشت'},
    'user': {'id': 7, 'n_code': '0000000000'},
    'assignee': {'id': 9, 'n_code': '1111111111'},
    'activities': [
      {
        'id': 1,
        'action': 'accepted',
        'description': 'تیکت پذیرفته شد',
        'user_id': 9,
      },
    ],
    'attachments': [
      {'id': 5, 'file_name': 'screen.png', 'file_size': 20480, 'url': 'u'},
    ],
  },
};

Widget _app(FakeApi api) {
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

void main() {
  ticketUserLabelTests();
  testWidgets('renders header, content, timeline and attachments', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4500);
    addTearDown(tester.view.reset);
    final api = FakeApi()..on('GET', '/api/tickets/11', body: _detail());
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(find.text('TK-11'), findsWidgets);
    expect(find.text('نصب نرم‌افزار'), findsOneWidget);
    expect(find.text('متن کامل تیکت'), findsOneWidget);
    expect(find.text('پذیرفته شد'), findsOneWidget);
    expect(find.text('screen.png'), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-deadline')), findsOneWidget);
    // Never the national code.
    expect(find.text('۰۰۰۰۰۰۰۰۰۰'), findsNothing);
    expect(find.text('کاربر #۷'), findsOneWidget);
    expect(find.text('0000000000'), findsNothing);
  });

  testWidgets('403 shows the no-access message', (tester) async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/tickets/11',
        status: 403,
        body: {'message': 'Unit not accessible.'},
      );
    await tester.pumpWidget(_app(api));
    await tester.pumpAndSettle();
    expect(find.text('به این تیکت دسترسی ندارید.'), findsOneWidget);
  });

  test('formatFileSize', () {
    expect(formatFileSize(500), '۵۰۰ بایت');
    expect(formatFileSize(20480), '۲۰ کیلوبایت');
  });
}

void ticketUserLabelTests() {
  test('ticketUserLabel prefers the name and falls back to the id', () {
    const named = UserRef(id: 7, nCode: '', name: ' دکتر رضایی ');
    const unnamed = UserRef(id: 7, nCode: '');
    expect(ticketUserLabel(named, 7), 'دکتر رضایی');
    expect(ticketUserLabel(unnamed, 7), 'کاربر #۷');
    expect(ticketUserLabel(null, null), '—');
  });
}
