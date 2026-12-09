import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:hdashboard/features/notifications/unread_count_controller.dart';
import 'package:hdashboard/features/notifications/unread_count_poller.dart';
import 'package:hdashboard/features/shell/offline_banner.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom navigation around the module branches. Back on a non-home tab
/// returns to the home tab before the app exits.
class MainShell extends ConsumerWidget {
  const MainShell({required this.shell, required this.modules, super.key});

  final StatefulNavigationShell shell;
  final List<AppModule> modules;

  /// Branches exist for every module; the bar shows only [modules].
  int get _selected {
    final i = modules.indexOf(AppModule.values[shell.currentIndex]);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider);
    final atRoot = shell.currentIndex == 0;
    return UnreadCountPoller(
      child: PopScope(
        canPop: atRoot,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) shell.goBranch(0);
        },
        child: Scaffold(
          body: Column(
            children: [
              const OfflineBanner(),
              Expanded(child: shell),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selected,
            onDestinationSelected: (i) {
              final branch = AppModule.values.indexOf(modules[i]);
              shell.goBranch(
                branch,
                initialLocation: branch == shell.currentIndex,
              );
            },
            destinations: [
              for (final m in modules)
                NavigationDestination(
                  icon: _icon(m, unread, selected: false),
                  selectedIcon: _icon(m, unread, selected: true),
                  label: m.label,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _icon(AppModule m, int unread, {required bool selected}) {
    final icon = Icon(selected ? m.selectedIcon : m.icon);
    if (m != AppModule.notifications || unread <= 0) return icon;
    return Badge(label: Text(unread > 99 ? '99+' : '$unread'), child: icon);
  }
}
