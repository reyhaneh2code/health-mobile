import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

ProviderContainer _make(
  FakeApi api,
  MemoryTokenStore store,
  void Function(void Function()) addTearDown,
) {
  final c = ProviderContainer(
    overrides: [
      ...testOverrides(store: store),
      apiClientProvider.overrideWithValue(
        makeFakeClientWith(api, store).client,
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('valid token: stays signed in after GET /api/user', () async {
    final api = FakeApi()..on('GET', '/api/user', body: {'id': 1});
    final store = MemoryTokenStore('t');
    final c = _make(api, store, addTearDown);
    expect(c.read(authControllerProvider), AuthStatus.unknown);
    await _settle();
    expect(c.read(authControllerProvider), AuthStatus.signedIn);
    expect(api.requests.where((r) => r.path == '/api/user'), hasLength(1));
    expect(c.read(sessionNoticeProvider), isNull);
  });

  test('revoked token: 401 clears token and shows expiry notice', () async {
    final api = FakeApi()..on('GET', '/api/user', status: 401, body: {});
    final store = MemoryTokenStore('t');
    final c = _make(api, store, addTearDown);
    c.read(authControllerProvider);
    await _settle();
    expect(c.read(authControllerProvider), AuthStatus.signedOut);
    expect(await store.read(), isNull);
    expect(c.read(sessionNoticeProvider), sessionExpiredMessage);
  });

  test('server error keeps the user signed in', () async {
    final api = FakeApi()..on('GET', '/api/user', status: 500, body: {});
    final c = _make(api, MemoryTokenStore('t'), addTearDown);
    c.read(authControllerProvider);
    await _settle();
    expect(c.read(authControllerProvider), AuthStatus.signedIn);
  });

  test('401 from any later request signs out; login 401 is ignored', () async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {})
      ..on('GET', '/api/todos', status: 401, body: {});
    final store = MemoryTokenStore('t');
    final c = _make(api, store, addTearDown);
    c.read(authControllerProvider);
    await _settle();
    await expectLater(
      c.read(apiClientProvider).get('/api/todos'),
      throwsA(anything),
    );
    await _settle();
    expect(c.read(authControllerProvider), AuthStatus.signedOut);

    // While signed out another 401 (e.g. wrong password) adds no notice.
    c.read(sessionNoticeProvider.notifier).show(null);
    await expectLater(
      c.read(apiClientProvider).get('/api/todos'),
      throwsA(anything),
    );
    await _settle();
    expect(c.read(sessionNoticeProvider), isNull);
  });

  test('signIn clears the notice', () async {
    final api = FakeApi()..on('GET', '/api/user', status: 401, body: {});
    final c = _make(api, MemoryTokenStore('t'), addTearDown);
    c.read(authControllerProvider);
    await _settle();
    await c.read(authControllerProvider.notifier).signIn('new');
    expect(c.read(sessionNoticeProvider), isNull);
    expect(c.read(authControllerProvider), AuthStatus.signedIn);
  });
}
