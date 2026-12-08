import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/features/update/update_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// «نسخه جدید موجود است» banner with a download link; empty when up to date.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(availableUpdateProvider).value;
    if (update == null) return const SizedBox.shrink();
    return MaterialBanner(
      leading: const Icon(Icons.system_update),
      content: Text('نسخه جدید ${update.version} موجود است'),
      actions: [
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse(update.downloadUrl),
            mode: LaunchMode.externalApplication,
          ),
          child: const Text('دانلود'),
        ),
      ],
    );
  }
}
