import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom-bar tabs. `home` and `more` are always present.
enum AppModule {
  home('/home', 'خانه', Icons.home_outlined, Icons.home),
  notifications(
    '/notifications',
    'اعلان‌ها',
    Icons.notifications_outlined,
    Icons.notifications,
  ),
  tickets(
    '/tickets',
    'تیکت‌ها',
    Icons.confirmation_number_outlined,
    Icons.confirmation_number,
  ),
  todos('/todos', 'کارها', Icons.checklist_outlined, Icons.checklist),
  more('/more', 'بیشتر', Icons.menu, Icons.menu_open);

  const AppModule(this.path, this.label, this.icon, this.selectedIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Modules the user may see, from the probed [Capabilities] (#13). While
/// the probe runs only the always-available tabs show.
final allowedModulesProvider = Provider<List<AppModule>>((ref) {
  final caps = ref.watch(currentCapabilitiesProvider);
  return [
    for (final m in AppModule.values)
      if (switch (m) {
        AppModule.tickets => caps.canSeeTickets,
        AppModule.todos => caps.can(Capability.todos),
        _ => true,
      })
        m,
  ];
});
