import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:hdashboard/core/router/app_router.dart';
import 'package:hdashboard/core/storage/token_store.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

void _allow(FakeApi api, Iterable<String> paths) {
  for (final p in paths) {
    api.on('GET', p, body: {'data': <Object>[]});
  }
}

void main() {
  hiddenModuleTests();
  meTests();
  test('plain user: only notifications, no probe allowed', () async {
    final api = FakeApi();
    for (final p in probeEndpoints.values) {
      api.on('GET', p, status: 403, body: {'message': 'forbidden'});
    }
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    final caps = await CapabilitiesRepository(fake.client).probe();
    expect(caps.granted, {Capability.notifications});
    expect(caps.isPartial, isFalse);
    expect(caps.canSeeTickets, isFalse);
  });

  test('ticket reader gets ticket write flags (inferred)', () async {
    final api = FakeApi();
    for (final p in probeEndpoints.values) {
      api.on('GET', p, status: 403, body: {});
    }
    _allow(api, ['/api/tickets']);
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    final caps = await CapabilitiesRepository(fake.client).probe();
    expect(
      caps.granted,
      containsAll([
        Capability.ticketsRead,
        Capability.ticketsCreate,
        Capability.ticketsManage,
      ]),
    );
    expect(caps.can(Capability.todos), isFalse);
    expect(api.requests.first.query['per_page'], 1);
  });

  test('server error is undecided: allowed but flagged partial', () async {
    final api = FakeApi()..on('GET', '/api/todos', status: 500, body: {});
    for (final p in probeEndpoints.values.where((p) => p != '/api/todos')) {
      api.on('GET', p, status: 403, body: {});
    }
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    final caps = await CapabilitiesRepository(fake.client).probe();
    expect(caps.can(Capability.todos), isTrue);
    expect(caps.isPartial, isTrue);
  });

  test('modules follow the probed capabilities', () async {
    final api = FakeApi()..on('GET', '/api/user', body: {'id': 1});
    for (final p in probeEndpoints.values) {
      api.on('GET', p, status: 403, body: {});
    }
    _allow(api, ['/api/todos']);
    final store = MemoryTokenStore('t');
    final fake = makeFakeClientWith(api, store);
    final c = makeContainer(
      addTearDown: addTearDown,
      token: 't',
      overrides: [apiClientProvider.overrideWithValue(fake.client)],
    );
    // Before sign-in resolves: baseline tabs only.
    expect(c.read(allowedModulesProvider), [
      AppModule.home,
      AppModule.notifications,
      AppModule.more,
    ]);
    c.listen(allowedModulesProvider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await c.read(capabilitiesProvider.future);
    expect(c.read(allowedModulesProvider), [
      AppModule.home,
      AppModule.notifications,
      AppModule.todos,
      AppModule.more,
    ]);
  });
}

void hiddenModuleTests() {
  test('hidden module paths go home', () {
    const allowed = [AppModule.home, AppModule.notifications, AppModule.more];
    expect(
      hiddenModuleRedirect(location: Uri.parse('/tickets/5'), allowed: allowed),
      '/home',
    );
    expect(
      hiddenModuleRedirect(location: Uri.parse('/todos'), allowed: allowed),
      '/home',
    );
    expect(
      hiddenModuleRedirect(
        location: Uri.parse('/notifications'),
        allowed: allowed,
      ),
      isNull,
    );
  });
}

void meTests() {
  test('abilities from /api/me map to capabilities in one request', () async {
    final api = FakeApi()
      ..on(
        'GET',
        '/api/me',
        body: {
          'abilities': [
            'notifications:read',
            'tickets:read',
            'tickets:write',
            'gis:read',
          ],
        },
      );
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    final caps = await CapabilitiesRepository(fake.client).load();
    expect(caps.granted, {
      Capability.notifications,
      Capability.ticketsRead,
      Capability.ticketsCreate,
      Capability.ticketsManage,
      Capability.map,
    });
    expect(caps.isPartial, isFalse);
    expect(api.requests, hasLength(1));
  });

  test('read-only ticket token gets no write flags', () {
    final caps = CapabilitiesRepository.fromAbilities(['tickets:read']);
    expect(caps.can(Capability.ticketsRead), isTrue);
    expect(caps.can(Capability.ticketsCreate), isFalse);
    expect(caps.can(Capability.todos), isFalse);
  });

  test('old server without /api/me falls back to probes', () async {
    final api = FakeApi()..on('GET', '/api/me', status: 404, body: {});
    for (final p in probeEndpoints.values) {
      api.on('GET', p, status: 403, body: {});
    }
    _allow(api, ['/api/todos']);
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    final caps = await CapabilitiesRepository(fake.client).load();
    expect(caps.can(Capability.todos), isTrue);
    expect(caps.can(Capability.hr), isFalse);
  });

  test('unreachable /api/me falls back to probes (partial)', () async {
    final api = FakeApi()..on('GET', '/api/me', status: 500, body: {});
    for (final p in probeEndpoints.values) {
      api.on('GET', p, status: 500, body: {});
    }
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    final caps = await CapabilitiesRepository(fake.client).load();
    expect(caps.isPartial, isTrue);
    expect(caps.can(Capability.ticketsRead), isTrue);
  });

  test('401 on /api/me is rethrown', () async {
    final api = FakeApi()..on('GET', '/api/me', status: 401, body: {});
    final fake = makeFakeClientWith(api, MemoryTokenStore('t'));
    expect(
      CapabilitiesRepository(fake.client).load(),
      throwsA(isA<ApiFailure>()),
    );
  });
}
