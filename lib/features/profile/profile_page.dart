import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hdashboard/core/capabilities/capabilities.dart';
import 'package:hdashboard/core/capabilities/capabilities_repository.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/core/widgets/state_views.dart';
import 'package:hdashboard/features/auth/auth_repository.dart';
import 'package:hdashboard/features/home/home_page.dart';
import 'package:hdashboard/features/notifications/background/background_controller.dart';
import 'package:hdashboard/features/profile/theme_controller.dart';
import 'package:hdashboard/features/server/server_url_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Signed-in user as returned by `GET /api/user`. The backend returns the
/// raw `User` model (`id`, `n_code`, ...); every field is optional here.
class UserProfile {
  const UserProfile({this.id, this.nCode});

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: json['id'] is num ? (json['id'] as num).toInt() : null,
    nCode: json['n_code']?.toString(),
  );

  final int? id;
  final String? nCode;
}

/// Profile of the current user. Auto-disposed so it reloads on each visit
/// and never outlives the session view.
final FutureProvider<UserProfile> userProfileProvider =
    FutureProvider.autoDispose<UserProfile>((ref) async {
      final json = await ref.watch(authRepositoryProvider).fetchUser();
      return UserProfile.fromJson(json);
    });

/// App version, e.g. `0.1.0+1`.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version}+${info.buildNumber}';
});

/// "More" tab: profile, theme, server address, version, logout.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final mode = ref.watch(themeModeProvider);
    final server = ref.watch(serverUrlProvider);
    final version = ref.watch(appVersionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('پروفایل و تنظیمات')),
      body: ListView(
        children: [
          profile.when(
            loading: () => const SizedBox(height: 96, child: LoadingView()),
            error: (e, _) => SizedBox(
              height: 160,
              child: ErrorView(
                message: e is ApiFailure
                    ? e.message
                    : 'دریافت اطلاعات کاربر ممکن نشد.',
                onRetry: () => ref.invalidate(userProfileProvider),
              ),
            ),
            data: (u) => ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: const Text('کاربر'),
              subtitle: Text(
                u.nCode == null ? 'شناسه ${u.id ?? '-'}' : 'کد ملی ${u.nCode}',
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.start,
              ),
            ),
          ),
          const Divider(),
          if (ref.watch(currentCapabilitiesProvider).can(Capability.hardware))
            ListTile(
              leading: const Icon(Icons.computer_outlined),
              title: const Text('سخت‌افزار'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.go('/more/hardware'),
            ),
          if (ref.watch(currentCapabilitiesProvider).can(Capability.map))
            ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('نقشه'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.go('/more/map'),
            ),
          if (ref.watch(currentCapabilitiesProvider).can(Capability.hr))
            ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: const Text('نیروی انسانی'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => context.go('/more/hr'),
            ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text('تم'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('سیستم')),
                ButtonSegment(value: ThemeMode.light, label: Text('روشن')),
                ButtonSegment(value: ThemeMode.dark, label: Text('تیره')),
              ],
              selected: {mode},
              onSelectionChanged: (s) =>
                  ref.read(themeModeProvider.notifier).set(s.first),
            ),
          ),
          const Divider(),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('اعلان در پس‌زمینه'),
            subtitle: const Text(
              'هر ۱۵ دقیقه یک‌بار اعلان‌های جدید بررسی می‌شود',
            ),
            value: ref.watch(backgroundAlertsEnabledProvider),
            onChanged: (v) => unawaited(
              ref
                  .read(backgroundAlertsEnabledProvider.notifier)
                  .set(enabled: v),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: const Text('آدرس سرور'),
            subtitle: Text(
              server.isEmpty ? 'تنظیم نشده' : server,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('نسخه اپ'),
            subtitle: Text(
              version.maybeWhen(data: (v) => v, orElse: () => '...'),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
            ),
          ),
          const Divider(),
          ListTile(
            leading: Icon(
              Icons.logout,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('خروج از حساب'),
            onTap: () => confirmAndSignOut(context, ref),
          ),
        ],
      ),
    );
  }
}
