import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/hr/hr_models.dart';
import 'package:hdashboard/features/hr/hr_page.dart';
import 'package:hdashboard/features/hr/hr_repository.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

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
  ..on(
    'GET',
    '/api/hr/stats',
    body: {
      'data': {
        'total_personnel': 42,
        'by_unit': {'مرکز': 10},
        'by_semat': {'پرستار': 30, 'پزشک': 12},
        'by_tahsil': <String, int>{},
        'by_estekhdam': {'رسمی': 20},
        'by_radif': <String, int>{},
      },
    },
  )
  ..on(
    'GET',
    '/api/hr/analytics/headcount-trend',
    body: {
      'data': [
        {'month': '2026-11', 'count': 40},
        {'month': '2026-12', 'count': 42},
      ],
    },
  )
  ..on(
    'GET',
    '/api/hr/analytics/vacancy-trend',
    body: {
      'data': [
        {'month': '2026-12', 'count': 3},
      ],
    },
  )
  ..on(
    'GET',
    '/api/hr/analytics/staffing-ratio',
    body: {
      'data': {
        'by_unit_type': {'مرکز': 5},
        'by_semat': {'پرستار': 30},
      },
    },
  )
  ..on(
    'GET',
    '/api/hr/vacancies',
    body: {
      'data': [
        {'id': 9, 'name': 'پایگاه خالی', 'parent_id': 1},
      ],
      'meta': {'total': 1},
    },
  )
  ..on(
    'GET',
    '/api/hr/org-chart/expandable',
    body: {
      'data': [
        {
          'id': 1,
          'name': 'شبکه',
          'unit_type': 'استان',
          'personnel_count': 5,
          'has_children': true,
        },
        {
          'id': 2,
          'name': 'ستاد',
          'unit_type': null,
          'personnel_count': 2,
          'has_children': false,
        },
      ],
      'meta': {'initial_limit': 20},
    },
  )
  ..on(
    'GET',
    '/api/hr/org-chart/subtree/1',
    body: {
      'data': [
        {
          'id': 3,
          'name': 'مرکز بهداشت',
          'unit_type': 'مرکز',
          'personnel_count': 4,
          'has_children': false,
          'children': <Object>[],
        },
      ],
    },
  );

void main() {
  test('models parse aggregates and Jalali month names', () {
    final s = HrStats.fromJson({
      'total_personnel': 3,
      'by_semat': {'a': 2},
    });
    expect(s.totalPersonnel, 3);
    expect(s.bySemat['a'], 2);
    expect(s.byUnit, isEmpty);
    expect(const TrendPoint(month: '2026-12', count: 1).jalaliMonthName, 'آذر');
    expect(const TrendPoint(month: 'bad', count: 1).jalaliMonthName, '');
    final n = OrgNode.fromJson({
      'id': 1,
      'name': 'x',
      'children': [
        {'id': 2, 'name': 'y'},
      ],
    });
    expect(n.hasChildren, isTrue);
    expect(n.children!.single.id, 2);
  });

  test('repository never calls personnel endpoints', () async {
    final api = _api();
    final c = _container(api);
    addTearDown(c.dispose);
    final repo = c.read(hrRepositoryProvider);
    expect((await repo.stats()).totalPersonnel, 42);
    expect((await repo.headcountTrend(months: 6)).length, 2);
    expect(api.requests.last.query['months'], 6);
    expect((await repo.vacancies()).total, 1);
    expect((await repo.staffingRatio()).bySemat['پرستار'], 30);
    expect((await repo.orgRoots()).length, 2);
    expect(api.requests.where((r) => r.path.contains('personnel')), isEmpty);
  });

  testWidgets('page shows stats, trends and lazy org chart', (tester) async {
    final api = _api();
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: HrPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('۴۲'), findsWidgets);
    expect(find.text('روند نیرو'), findsOneWidget);
    expect(find.text('شبکه', skipOffstage: false), findsOneWidget);
    expect(find.text('مرکز بهداشت', skipOffstage: false), findsNothing);

    await tester.scrollUntilVisible(
      find.text('شبکه'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('شبکه'));
    await tester.pumpAndSettle();
    expect(find.text('مرکز بهداشت'), findsOneWidget);
    expect(api.requests.where((r) => r.path.contains('personnel')), isEmpty);
  });

  testWidgets('403 shows an error with retry', (tester) async {
    final api = FakeApi()
      ..on('GET', '/api/hr/stats', status: 403, body: {'message': 'no'});
    final c = _container(api);
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: HrStatsSection()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تلاش مجدد'), findsOneWidget);
  });
}
