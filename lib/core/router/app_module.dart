import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Modules the user may see. Until capability detection (#13) lands every
/// module is shown; #13 overrides this provider from `Capabilities`.
final allowedModulesProvider = Provider<List<AppModule>>(
  (ref) => AppModule.values,
);
