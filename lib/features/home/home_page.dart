import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/jalali_format.dart';
import 'package:hdashboard/features/auth/auth_controller.dart';
import 'package:hdashboard/features/update/update_banner.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for confirmation, then signs out. Returns once finished.
Future<void> confirmAndSignOut(BuildContext context, WidgetRef ref) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('خروج از حساب'),
      content: const Text('آیا می‌خواهید از حساب خود خارج شوید؟'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('خروج'),
        ),
      ],
    ),
  );
  if (ok ?? false) {
    await ref.read(authControllerProvider.notifier).signOut();
  }
}

/// Placeholder home; summary cards arrive later.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('داشبورد سلامت'),
        actions: [
          IconButton(
            tooltip: 'خروج',
            icon: const Icon(Icons.logout),
            onPressed: () => confirmAndSignOut(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          const UpdateBanner(),
          Expanded(
            child: Center(child: Text(JalaliFormat.dateLong(DateTime.now()))),
          ),
        ],
      ),
    );
  }
}
