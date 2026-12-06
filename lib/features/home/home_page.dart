import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:material_ui/material_ui.dart';

/// Placeholder home; summary cards arrive later.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('داشبورد سلامت')),
      body: Center(child: Text(JalaliFormat.dateLong(DateTime.now()))),
    );
  }
}
