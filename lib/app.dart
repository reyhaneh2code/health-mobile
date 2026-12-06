import 'package:hdashboard/core/config/app_config.dart';
import 'package:hdashboard/core/theme/app_theme.dart';
import 'package:hdashboard/features/showcase/showcase_page.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the app. Router arrives in a later issue.
class App extends StatelessWidget {
  const App({required this.config, super.key});

  final AppConfig config;

  static const locale = Locale('fa', 'IR');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
      home: ShowcasePage(envName: config.env.name),
    );
  }
}
