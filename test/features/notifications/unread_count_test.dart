import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/notifications/unread_count_controller.dart';
import 'package:hdashboard/features/notifications/unread_count_poller.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../support/test_container.dart';

const _path = '/api/notifications/unread-count';

int _calls(FakeApi api) => api.requests.where((r) => r.path == _path).length;

ProviderContainer _container(FakeApi api, {bool polling = false}) {
  final store = MemoryTokenStore('t');
  final c = ProviderContainer(
    overrides: [
      ...testOverrides(store: store, pollUnread: polling),
      apiClientProvider.overrideWithValue(
        makeFakeClientWith(api, store).client,
      ),
    ],
  );
  addTearDown(c.dispose);
  c.read(authControllerProvider);
  return c;
}

Future<ProviderContainer> _signedIn(FakeApi api) async {
  final c = _container(api);
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return c;
}

void main() {
  test('refresh reads the count, failure keeps the old value', () async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {})
      ..on('GET', _path, body: {'count': 7});
    final c = await _signedIn(api);
    await c.read(unreadCountProvider.notifier).refresh();
    expect(c.read(unreadCountProvider), 7);

    api.on('GET', _path, status: 500, body: {'message': 'boom'});
    await c.read(unreadCountProvider.notifier).refresh();
    expect(c.read(unreadCountProvider), 7);
  });

  test('markedRead decrements at once then confirms with the server', () async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {})
      ..on('GET', _path, body: {'count': 3});
    final c = await _signedIn(api);
    await c.read(unreadCountProvider.notifier).refresh();
    api.on('GET', _path, body: {'count': 1});
    final f = c.read(unreadCountProvider.notifier).markedRead();
    expect(c.read(unreadCountProvider), 2);
    await f;
    expect(c.read(unreadCountProvider), 1);
  });

  testWidgets('poller polls every 60s, stops in background, resumes once', (
    tester,
  ) async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {})
      ..on('GET', _path, body: {'count': 2});
    final c = _container(api, polling: true);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(
          home: UnreadCountPoller(child: SizedBox.shrink()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 10));
    expect(_calls(api), 1);
    expect(c.read(unreadCountProvider), 2);

    await tester.pump(unreadPollInterval);
    await tester.pump(const Duration(milliseconds: 10));
    expect(_calls(api), 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(unreadPollInterval * 3);
    expect(_calls(api), 2);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 10));
    expect(_calls(api), 3);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('count resets when the user signs out', () async {
    final api = FakeApi()
      ..on('GET', '/api/user', body: {})
      ..on('GET', _path, body: {'count': 5})
      ..on('POST', '/api/logout', status: 204);
    final c = await _signedIn(api);
    await c.read(unreadCountProvider.notifier).refresh();
    expect(c.read(unreadCountProvider), 5);
    c.read(authControllerProvider.notifier).markSignedOut();
    expect(c.read(unreadCountProvider), 0);
  });

  test('sends If-None-Match and reuses the count on 304', () async {
    final f = makeFakeClient();
    f.api.on('GET', _path, body: {'count': 4}, etag: '"abc"');
    final repo = UnreadCountRepository(f.client);
    expect(await repo.fetch(), 4);
    expect(f.api.requests.last.headers['If-None-Match'], isNull);
    expect(await repo.fetch(), 4);
    expect(f.api.requests.last.headers['If-None-Match'], '"abc"');

    f.api.on('GET', _path, body: {'count': 5}, etag: '"def"');
    expect(await repo.fetch(), 5);
    repo.reset();
    expect(await repo.fetch(), 5);
    expect(f.api.requests.last.headers['If-None-Match'], isNull);
  });
}
