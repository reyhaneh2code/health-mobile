import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/auth/login_page.dart';
import 'package:hdashboard/features/hardware/hardware_detail_page.dart';
import 'package:hdashboard/features/hardware/hardware_page.dart';
import 'package:hdashboard/features/home/home_page.dart';
import 'package:hdashboard/features/hr/hr_page.dart';
import 'package:hdashboard/features/map/map_page.dart';
import 'package:hdashboard/features/notifications/notifications_page.dart';
import 'package:hdashboard/features/profile/profile_page.dart';
import 'package:hdashboard/features/server/server_settings_page.dart';
import 'package:hdashboard/features/shell/main_shell.dart';
import 'package:hdashboard/features/shell/not_found_page.dart';
import 'package:hdashboard/features/tickets/new_ticket_page.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/tickets_page.dart';
import 'package:hdashboard/features/todos/todos_page.dart';
import 'package:material_ui/material_ui.dart';

const loginPath = '/login';
const splashPath = '/splash';
const serverSettingsPath = '/server';

/// Read-only hardware section, opened from the «بیشتر» tab.
const hardwarePath = '/more/hardware';

/// Read-only map, opened from the «بیشتر» tab.
const mapPath = '/more/map';

/// Read-only HR dashboard, opened from the «بیشتر» tab.
const hrPath = '/more/hr';

/// Pure redirect rule, kept separate so it is easy to test.
String? redirectFor({required AuthStatus status, required Uri location}) {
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

/// Sends the user home when [location] belongs to a module they may not use.
String? hiddenModuleRedirect({
  required Uri location,
  required List<AppModule> allowed,
}) {
  for (final m in AppModule.values) {
    final inside =
        location.path == m.path || location.path.startsWith('${m.path}/');
    if (inside && !allowed.contains(m)) return AppModule.home.path;
  }
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  // The router is built once: every module has its branch, and capability
  // changes only hide tabs (MainShell) and bounce hidden paths home, so the
  // current location survives the post-login capability probe.
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(authControllerProvider, (_, _) => refresh.value++)
    ..listen(capabilitiesProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final status = ref.read(authControllerProvider);
      final base = redirectFor(status: status, location: state.uri);
      if (base != null || status != AuthStatus.signedIn) return base;
      // Only enforce once the probe has answered, so a deep link is not
      // lost while capabilities are still loading.
      if (!ref.read(capabilitiesProvider).hasValue) return null;
      final hidden = hiddenModuleRedirect(
        location: state.uri,
        allowed: ref.read(allowedModulesProvider),
      );
      if (hidden != null) return hidden;
      final inHardware =
          state.uri.path == hardwarePath ||
          state.uri.path.startsWith('$hardwarePath/');
      if (inHardware &&
          !ref.read(currentCapabilitiesProvider).can(Capability.hardware)) {
        return AppModule.more.path;
      }
      if (state.uri.path == mapPath &&
          !ref.read(currentCapabilitiesProvider).can(Capability.map)) {
        return AppModule.more.path;
      }
      return null;
    },
    errorBuilder: (context, state) => NotFoundPage(location: state.uri.path),
    routes: [
      GoRoute(
        path: splashPath,
        builder: (_, _) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: loginPath, builder: (_, _) => const LoginPage()),
      GoRoute(
        path: serverSettingsPath,
        builder: (_, _) => const ServerSettingsPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            MainShell(shell: shell, modules: ref.watch(allowedModulesProvider)),
        branches: [for (final m in AppModule.values) _branch(m)],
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
          AppModule.more => const ProfilePage(),
          AppModule.notifications => const NotificationsPage(),
          AppModule.tickets => const TicketsPage(),
          AppModule.todos => const TodosPage(),
        },
        routes: [
          if (m == AppModule.more)
            GoRoute(
              path: 'hardware',
              builder: (_, _) => const HardwarePage(),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) => HardwareDetailPage(
                    hardwareId:
                        int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
                  ),
                ),
              ],
            ),
          if (m == AppModule.more)
            GoRoute(path: 'hr', builder: (_, _) => const HrPage()),
          if (m == AppModule.more)
            GoRoute(path: 'map', builder: (_, _) => const MapPage()),
          if (m == AppModule.tickets)
            GoRoute(path: 'new', builder: (_, _) => const NewTicketPage()),
          if (m == AppModule.tickets)
            GoRoute(
              path: ':id',
              builder: (_, state) => TicketDetailPage(
                ticketId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
              ),
            ),
        ],
      ),
    ],
  );
}
