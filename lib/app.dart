import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/router/app_router.dart';
import 'package:hdashboard/core/theme/app_theme.dart';
import 'package:hdashboard/features/notifications/background/background_controller.dart';
import 'package:hdashboard/features/profile/theme_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the app.
class App extends ConsumerWidget {
  const App({required this.config, super.key});

  final AppConfig config;

  static const locale = Locale('fa', 'IR');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(backgroundSyncProvider);
    return MaterialApp.router(
      routerConfig: ref.watch(routerProvider),
      debugShowCheckedModeBanner: !config.isProd,
      title: 'داشبورد سلامت',
      locale: locale,
      supportedLocales: const [locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
    );
  }
}
