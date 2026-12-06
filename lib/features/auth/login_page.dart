import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/router/app_router.dart';
import 'package:material_ui/material_ui.dart';

/// Placeholder; the real form arrives with issue #9.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ورود')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('صفحه ورود'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => context.go(serverSettingsPath),
              child: const Text('آدرس سرور'),
            ),
          ],
        ),
      ),
    );
  }
}
