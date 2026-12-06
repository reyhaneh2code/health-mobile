import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/auth/login_page.dart';
import 'package:hdashboard/features/home/home_page.dart';
import 'package:hdashboard/features/server/server_settings_page.dart';
import 'package:hdashboard/features/shell/main_shell.dart';
import 'package:hdashboard/features/shell/not_found_page.dart';
import 'package:hdashboard/features/shell/placeholder_page.dart';
import 'package:material_ui/material_ui.dart';

const loginPath = '/login';
const splashPath = '/splash';
const serverSettingsPath = '/server';

/// Pure redirect rule, kept separate so it is easy to test.
String? redirectFor({
  required AuthStatus status,
  required Uri location,
}) {
  final path = location.path;
  if (status == AuthStatus.unknown) {
    return path == splashPath ? null : splashPath;
  }
  if (status == AuthStatus.signedOut) {
    if (path == loginPath || path == serverSettingsPath) return null;
    final from = (path == splashPath || path == '/')
        ? null
        : location.toString();
    return Uri(
      path: loginPath,
      queryParameters: from == null ? null : {'from': from},
    ).toString();
  }
  // Signed in.
  if (path == loginPath || path == splashPath || path == '/') {
    final from = location.queryParameters['from'];
    return (from != null && from.startsWith('/')) ? from : AppModule.home.path;
  }
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final modules = ref.watch(allowedModulesProvider);
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(authControllerProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) => redirectFor(
      status: ref.read(authControllerProvider),
      location: state.uri,
    ),
    errorBuilder: (context, state) => NotFoundPage(location: state.uri.path),
    routes: [
      GoRoute(
        path: splashPath,
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(path: loginPath, builder: (_, _) => const LoginPage()),
      GoRoute(
        path: serverSettingsPath,
        builder: (_, _) => const ServerSettingsPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            MainShell(shell: shell, modules: modules),
        branches: [for (final m in modules) _branch(m)],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

StatefulShellBranch _branch(AppModule m) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: m.path,
        builder: (_, _) => switch (m) {
          AppModule.home => const HomePage(),
          _ => PlaceholderPage(title: m.label),
        },
        routes: [
          if (m == AppModule.tickets)
            GoRoute(
              path: ':id',
              builder: (_, state) => PlaceholderPage(
                title: 'تیکت ${state.pathParameters['id']}',
                showBack: true,
              ),
            ),
        ],
      ),
    ],
  );
}
