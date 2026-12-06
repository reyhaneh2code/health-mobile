import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom navigation around the module branches. Back on a non-home tab
/// returns to the home tab before the app exits.
class MainShell extends StatelessWidget {
  const MainShell({required this.shell, required this.modules, super.key});

  final StatefulNavigationShell shell;
  final List<AppModule> modules;

  @override
  Widget build(BuildContext context) {
    final atRoot = shell.currentIndex == 0;
    return PopScope(
      canPop: atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            for (final m in modules)
              NavigationDestination(
                icon: Icon(m.icon),
                selectedIcon: Icon(m.selectedIcon),
                label: m.label,
              ),
          ],
        ),
      ),
    );
  }
}
