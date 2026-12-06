// Sample *unit* test: the pattern every feature repository test follows
// (FakeApi + fixtures + ApiClient).
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/api_failure.dart';

import '../../support/fake_api.dart';
import '../../support/fixtures.dart';

void main() {
  test('paginated notifications parse from fixture', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/notifications', body: fixture('notifications_page'));
    final page = await f.client.getPage<Map<String, dynamic>>(
      '/api/notifications',
      (m) => m,
    );
    expect(page.items, hasLength(2));
    expect(page.total, 2);
    expect(page.hasMore, isFalse);
    expect(page.items.first['is_read'], isFalse);
  });

  test('ticket list is paginated with more pages', () async {
    final f = makeFakeClient();
    f.api.on('GET', '/api/tickets', body: fixture('tickets_page'));
    final page = await f.client.getPage<Map<String, dynamic>>(
      '/api/tickets',
      (m) => m,
      query: {'page': 1},
    );
    expect(page.items.first['ticket_code'], 'TK-1405-0012');
    expect(page.hasMore, isTrue);
    expect(f.api.requests.single.headers['Authorization'], 'Bearer test-token');
  });

  test('unknown route maps to notFound failure', () async {
    final f = makeFakeClient();
    await expectLater(
      f.client.get('/api/nope'),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.kind,
          'kind',
          ApiFailureKind.notFound,
        ),
      ),
    );
  });
}
