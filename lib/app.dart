import 'package:hdashboard/core/config/app_config.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget of the app. Theme, router and l10n arrive in later issues.
class App extends StatelessWidget {
  const App({required this.config, super.key});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: !config.isProd,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0E7C66),
        useMaterial3: true,
      ),
      home: Scaffold(
        body: Center(child: Text(config.env.name)),
      ),
    );
  }
}
