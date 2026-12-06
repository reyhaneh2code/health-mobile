import 'package:material_ui/material_ui.dart';

/// Stand-in for a module screen that a later issue builds.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({
    required this.title,
    this.showBack = false,
    super.key,
  });

  final String title;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: showBack,
      ),
      body: const Center(child: Text('به‌زودی')),
    );
  }
}
