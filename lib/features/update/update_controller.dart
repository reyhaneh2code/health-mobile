import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/features/update/update_checker.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Provides the checker (override in tests).
final updateCheckerProvider = Provider<UpdateChecker>((ref) => UpdateChecker());

/// Newer release available, or null. Checked once per app session.
final availableUpdateProvider = FutureProvider<UpdateInfo?>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return await ref.read(updateCheckerProvider).check(info.version);
});
