import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:material_ui/material_ui.dart';

/// «X دقیقه پیش» style age of a sync, in Persian digits.
String syncAgeText(DateTime syncedAt, DateTime now) {
  final d = now.difference(syncedAt);
  final String age;
  if (d.inMinutes < 1) {
    age = 'لحظاتی پیش';
  } else if (d.inMinutes < 60) {
    age = '${d.inMinutes} دقیقه پیش';
  } else if (d.inHours < 24) {
    age = '${d.inHours} ساعت پیش';
  } else {
    age = '${d.inDays} روز پیش';
  }
  return Digits.toPersian(age);
}

/// Shown above the content while a list came from the offline cache.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final since = ref.watch(offlineSinceProvider);
    if (since == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Icon(
                Icons.cloud_off,
                size: 18,
                color: scheme.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'بدون اتصال، داده‌های ${syncAgeText(since, DateTime.now())}',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
