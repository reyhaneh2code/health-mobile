import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/hardware/hardware_detail_page.dart';
import 'package:hdashboard/features/hardware/hardware_models.dart';
import 'package:hdashboard/features/hardware/hardware_page.dart';
import 'package:hdashboard/features/hardware/hardware_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Map<String, dynamic> _hw(int id, {bool shutdown = false}) => {
  'id': id,
  'n_code': '0012345678',
  'pc_name': 'PC-$id',
  'type': 'Desktop',
  'os': 'Windows 11',
  'ip_local': '10.0.0.$id',
  'shutdown': shutdown,
  'mark': id == 2,
  'person': {'n_code': '0012345678', 'name': 'علی رضایی', 'unit': 'مرکز'},
};

Map<String, dynamic> _page(List<Map<String, dynamic>> d) => {
  'data': d,
  'meta': {'current_page': 1, 'last_page': 1, 'total': d.length},
};

ProviderContainer _container(FakeApi api) {
  final store = MemoryTokenStore('t');
  return ProviderContainer(
    overrides: [
      ...testOverrides(store: store),
      apiClientProvider.overrideWithValue(
        makeFakeClientWith(api, store).client,
      ),
    ],
  );
}

FakeApi _api() => FakeApi()
  ..on('GET', '/api/hardware', body: _page([_hw(1), _hw(2, shutdown: true)]))
  ..on(
    'GET',
    '/api/hardware/stats',
    body: {
      'success': true,
      'data': {
        'total': 12,
        'shutdown': 3,
        'by_type': {'Desktop': 9, 'Laptop': 3},
      },
    },
  )
  ..on('GET', '/api/hardware/1', body: {'success': true, 'data': _hw(1)})
  ..on(
    'GET',
    '/api/hardware/1/audits',
    body: {
      'data': [
        {
          'id': 5,
          'action': 'updated',
          'action_label': 'بروزرسانی',
          'source_label': 'وب',
          'created_at_jalali': '1405/09/17 10:30:00',
          'user': {'id': 1, 'n_code': '1', 'name': 'مدیر'},
          'changes': [
            {'field': 'ram', 'old': '4GB', 'new': '8GB'},
          ],
        },
      ],
      'meta': {'current_page': 1, 'last_page': 1, 'total': 1},
    },
  );

void main() {
  test('models parse server payloads', () {
    final s = HardwareStats.fromJson({
      'total': 4,
      'shutdown': 1,
      'by_type': {'PC': 4},
    });
    expect(s.byType['PC'], 4);
    final h = Hardware.fromJson(_hw(7));
    expect(h.personName, 'علی رضایی');
    expect(h.unitName, 'مرکز');
    expect(hardwareFieldLabel('ram'), 'RAM');
    expect(hardwareFieldLabel('zzz'), 'zzz');
  });

  test('list sends search, type and boolean filters', () async {
    final api = _api();
    final c = _container(api);
    addTearDown(c.dispose);
    await c
        .read(hardwareRepositoryProvider)
        .list(search: ' pc ', type: 'Laptop', shutdown: true);
    final q = api.requests.last.query;
    expect(q['search'], 'pc');
    expect(q['type'], 'Laptop');
    expect(q['shutdown'], 1);
    expect(q.containsKey('mark'), isFalse);
  });

  testWidgets('list page shows stats and items', (tester) async {
    final c = _container(_api());
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: HardwarePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PC-1'), findsOneWidget);
    expect(find.text('PC-2'), findsOneWidget);
    expect(find.text('۱۲'), findsOneWidget);
    expect(find.text('Laptop'), findsWidgets);
  });

  testWidgets('detail page shows fields and audit history', (tester) async {
    final c = _container(_api());
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: HardwareDetailPage(hardwareId: 1)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PC-1'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('بروزرسانی'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('بروزرسانی'));
    await tester.pumpAndSettle();
    expect(find.textContaining('4GB'), findsOneWidget);
  });
}
