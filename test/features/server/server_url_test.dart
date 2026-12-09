import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/cache/response_cache.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/server/connection_check.dart';
import 'package:hdashboard/features/server/server_settings_page.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:material_ui/material_ui.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.statusByPath);
  final Map<String, int> statusByPath;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final status = statusByPath[options.path];
    if (status == null) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'refused',
      );
    }
    return ResponseBody.fromString('{}', status);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(Map<String, int> m) => Dio()..httpClientAdapter = _Adapter(m);

void main() {
  group('normalizeServerUrl', () {
    test('adds scheme, keeps port, strips slash and /api', () {
      expect(normalizeServerUrl('10.0.0.5:8000'), 'http://10.0.0.5:8000');
      expect(
        normalizeServerUrl(' https://h.example.ir/ '),
        'https://h.example.ir',
      );
      expect(normalizeServerUrl('http://h.ir/api/'), 'http://h.ir');
      expect(normalizeServerUrl('http://h.ir/sub'), 'http://h.ir/sub');
    });
    test('rejects invalid input', () {
      expect(normalizeServerUrl(''), isNull);
      expect(normalizeServerUrl('ftp://x.ir'), isNull);
      expect(normalizeServerUrl('a b'), isNull);
      expect(normalizeServerUrl('http://x.ir?q=1'), isNull);
    });
  });

  group('checkConnection', () {
    test('/up 200 is ok', () async {
      expect(
        await checkConnection('http://s', dio: _dio({'/up': 200})),
        ConnectionResult.ok,
      );
    });
    test('falls back to /api/user 401', () async {
      final r = await checkConnection(
        'http://s',
        dio: _dio({'/up': 404, '/api/user': 401}),
      );
      expect(r, ConnectionResult.reachableViaApi);
      expect(r.isSuccess, isTrue);
    });
    test('other answers are not h-dashboard', () async {
      final r = await checkConnection(
        'http://s',
        dio: _dio({'/up': 404, '/api/user': 404}),
      );
      expect(r, ConnectionResult.notHDashboard);
    });
    test('no connection is unreachable', () async {
      expect(
        await checkConnection('http://s', dio: _dio({})),
        ConnectionResult.unreachable,
      );
    });
  });

  test('changing the URL repoints the client and clears the token', () async {
    final tokens = MemoryTokenStore('old');
    final urls = MemoryServerUrlStore();
    final container = ProviderContainer(
      overrides: [
        responseCacheProvider.overrideWithValue(MemoryResponseCache()),
        tokenStoreProvider.overrideWithValue(tokens),
        serverUrlStoreProvider.overrideWithValue(urls),
        initialServerUrlProvider.overrideWithValue('http://a'),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(apiClientProvider).baseUrl, 'http://a');

    await container.read(serverUrlProvider.notifier).change('http://b:8000');

    expect(container.read(apiClientProvider).baseUrl, 'http://b:8000');
    expect(await tokens.read(), isNull);
    expect(await urls.read(), 'http://b:8000');
    expect(container.read(serverUrlProvider), 'http://b:8000');
  });

  test('same URL keeps the token', () async {
    final tokens = MemoryTokenStore('keep');
    final container = ProviderContainer(
      overrides: [
        responseCacheProvider.overrideWithValue(MemoryResponseCache()),
        tokenStoreProvider.overrideWithValue(tokens),
        serverUrlStoreProvider.overrideWithValue(MemoryServerUrlStore()),
        initialServerUrlProvider.overrideWithValue('http://a'),
      ],
    );
    addTearDown(container.dispose);
    await container.read(serverUrlProvider.notifier).change('http://a');
    expect(await tokens.read(), 'keep');
  });

  test('loadServerUrl prefers stored value', () async {
    expect(
      await loadServerUrl(MemoryServerUrlStore('http://s'), 'http://d'),
      'http://s',
    );
    expect(await loadServerUrl(MemoryServerUrlStore(), 'http://d'), 'http://d');
  });

  testWidgets('page rejects invalid URL and saves a valid one', (tester) async {
    final tokens = MemoryTokenStore('t');
    final urls = MemoryServerUrlStore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          responseCacheProvider.overrideWithValue(MemoryResponseCache()),
          tokenStoreProvider.overrideWithValue(tokens),
          serverUrlStoreProvider.overrideWithValue(urls),
          initialServerUrlProvider.overrideWithValue('http://a'),
        ],
        child: const MaterialApp(
          locale: Locale('fa', 'IR'),
          home: ServerSettingsPage(),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'a b');
    await tester.tap(find.text('ذخیره'));
    await tester.pump();
    expect(find.textContaining('آدرس معتبر نیست'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '10.1.1.1:8000');
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(await urls.read(), 'http://10.1.1.1:8000');
    expect(await tokens.read(), isNull);
  });
}
