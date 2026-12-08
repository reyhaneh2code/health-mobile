import 'package:dio/dio.dart';
import 'package:hdashboard/features/update/app_version.dart';

/// A newer release published on GitHub.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.notes,
  });

  final AppVersion version;

  /// Direct APK link when the release has one, else the release page.
  final String downloadUrl;
  final String notes;
}

/// Reads the latest GitHub Release and tells whether it is newer than the
/// installed version. Failures (offline, rate limit, private repo) are
/// swallowed: an update hint must never break the app.
class UpdateChecker {
  UpdateChecker({
    Dio? dio,
    this.repo = 'reyhaneh2code/health-mobile',
  }) : _dio = dio ?? Dio();

  final Dio _dio;
  final String repo;

  Future<UpdateInfo?> check(String installedVersion) async {
    final installed = AppVersion.tryParse(installedVersion);
    if (installed == null) return null;
    try {
      final res = await _dio.get<Object?>(
        'https://api.github.com/repos/$repo/releases/latest',
        options: Options(
          headers: {'Accept': 'application/vnd.github+json'},
          receiveTimeout: const Duration(seconds: 10),
          sendTimeout: const Duration(seconds: 10),
        ),
      );
      return parse(res.data, installed);
    } on DioException {
      return null;
    }
  }

  /// Pure parsing step, exposed for tests.
  static UpdateInfo? parse(Object? data, AppVersion installed) {
    if (data is! Map<String, Object?>) return null;
    if (data['draft'] == true || data['prerelease'] == true) return null;
    final tag = data['tag_name'];
    if (tag is! String) return null;
    final version = AppVersion.tryParse(tag);
    if (version == null || !(version > installed)) return null;
    var url = data['html_url'] as String? ?? '';
    final assets = data['assets'];
    if (assets is List<Object?>) {
      for (final asset in assets) {
        if (asset is Map<String, Object?>) {
          final name = asset['name'];
          final link = asset['browser_download_url'];
          if (name is String && name.endsWith('.apk') && link is String) {
            url = link;
            break;
          }
        }
      }
    }
    if (url.isEmpty) return null;
    return UpdateInfo(
      version: version,
      downloadUrl: url,
      notes: data['body'] as String? ?? '',
    );
  }
}
