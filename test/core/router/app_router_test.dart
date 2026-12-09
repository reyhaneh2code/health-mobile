import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/cache/response_cache.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:hdashboard/core/router/app_router.dart';
import 'package:hdashboard/core/storage/token_store.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const config = AppConfig(
    env: AppEnv.staging,
    apiBaseUrl: 'https://x.invalid',
    sentryDsn: '',
  );

  group('redirectFor', () {
    test('unknown goes to splash', () {
      expect(
        redirectFor(status: AuthStatus.unknown, location: Uri.parse('/home')),
        splashPath,
      );
      expect(
        redirectFor(status: AuthStatus.unknown, location: Uri.parse('/splash')),
        isNull,
      );
    });

    test('signed out goes to login and remembers target', () {
      expect(
        redirectFor(
          status: AuthStatus.signedOut,
          location: Uri.parse('/tickets/5'),
        ),
        '/login?from=%2Ftickets%2F5',
      );
      expect(
        redirectFor(status: AuthStatus.signedOut, location: Uri.parse('/')),
        '/login',
      );
      expect(
        redirectFor(
          status: AuthStatus.signedOut,
          location: Uri.parse('/login'),
        ),
        isNull,
      );
      expect(
        redirectFor(
          status: AuthStatus.signedOut,
          location: Uri.parse('/server'),
        ),
        isNull,
      );
    });

    test('signed in leaves login for home or the remembered target', () {
      expect(
        redirectFor(status: AuthStatus.signedIn, location: Uri.parse('/login')),
        '/home',
      );
      expect(
        redirectFor(
          status: AuthStatus.signedIn,
          location: Uri.parse('/login?from=/tickets/5'),
        ),
        '/tickets/5',
      );
      expect(
        redirectFor(status: AuthStatus.signedIn, location: Uri.parse('/todos')),
        isNull,
      );
    });
  });

  Widget app(MemoryTokenStore store, {List<AppModule>? modules}) =>
      ProviderScope(
        overrides: [
          responseCacheProvider.overrideWithValue(MemoryResponseCache()),
          tokenStoreProvider.overrideWithValue(store),
          initialServerUrlProvider.overrideWithValue('https://x.invalid'),
          if (modules != null)
            allowedModulesProvider.overrideWithValue(modules),
        ],
        child: const App(config: config),
      );

  testWidgets('no token shows login', (tester) async {
    await tester.pumpWidget(app(MemoryTokenStore()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginButton')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('token shows home with bottom bar', (tester) async {
    await tester.pumpWidget(app(MemoryTokenStore('t')));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('اعلان‌ها'), findsOneWidget);
    expect(find.text('تیکت‌ها'), findsOneWidget);
  });

  testWidgets('tabs follow allowed modules', (tester) async {
    await tester.pumpWidget(
      app(
        MemoryTokenStore('t'),
        modules: [AppModule.home, AppModule.notifications, AppModule.more],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تیکت‌ها'), findsNothing);
    expect(find.text('اعلان‌ها'), findsOneWidget);
  });

  testWidgets('logout returns to login, login returns to home', (tester) async {
    await tester.pumpWidget(app(MemoryTokenStore('t')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NavigationBar)),
    );
    await tester.runAsync(
      () => container.read(authControllerProvider.notifier).signOut(),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginButton')), findsOneWidget);
    await container.read(authControllerProvider.notifier).signIn('x');
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('deep links and 404', (tester) async {
    await tester.pumpWidget(app(MemoryTokenStore('t')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NavigationBar)),
    );
    final router = container.read(routerProvider)..go('/tickets/42');
    await tester.pumpAndSettle();
    expect(find.text('جزئیات تیکت'), findsOneWidget);
    router.go('/todos');
    await tester.pumpAndSettle();
    expect(find.text('امروز'), findsOneWidget);
    router.go('/nope');
    await tester.pumpAndSettle();
    expect(find.text('صفحه پیدا نشد'), findsOneWidget);
    await tester.tap(find.text('بازگشت به خانه'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('deep link while signed out is restored after login', (
    tester,
  ) async {
    await tester.pumpWidget(app(MemoryTokenStore()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('loginButton'))),
    );
    container.read(routerProvider).go('/notifications');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('loginButton')), findsOneWidget);
    await container.read(authControllerProvider.notifier).signIn('x');
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(container.read(routerProvider).state.uri.path, '/notifications');
  });
}
