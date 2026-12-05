import 'package:hdashboard/app.dart';
import 'package:hdashboard/core/config/app_config.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(App(config: AppConfig.fromEnvironment()));
}
