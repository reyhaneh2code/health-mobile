import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/router/app_module.dart';
import 'package:material_ui/material_ui.dart';

/// In-app 404 for unknown or unavailable routes.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({required this.location, super.key});

  final String location;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('صفحه پیدا نشد')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off, size: 56),
            const SizedBox(height: 12),
            const Text('این صفحه وجود ندارد یا به آن دسترسی ندارید.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go(AppModule.home.path),
              child: const Text('بازگشت به خانه'),
            ),
          ],
        ),
      ),
    );
  }
}
