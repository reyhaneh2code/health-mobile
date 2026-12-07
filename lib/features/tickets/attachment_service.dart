import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_client.dart';
import 'package:hdashboard/core/network/providers.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Extensions shown inside the app as images.
const imageExtensions = {'jpg', 'jpeg', 'png'};

/// Lower-case extension of [fileName] without the dot, or `''`.
String fileExtension(String fileName) {
  final i = fileName.lastIndexOf('.');
  return i < 0 ? '' : fileName.substring(i + 1).toLowerCase();
}

/// Whether the attachment is previewed in-app (jpg/jpeg/png).
bool isImageAttachment(String fileName) =>
    imageExtensions.contains(fileExtension(fileName));

/// Whether the attachment is a PDF (opened in the system viewer).
bool isPdfAttachment(String fileName) => fileExtension(fileName) == 'pdf';

/// Replaces anything that is not safe in a file name.
String safeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  return cleaned.isEmpty ? 'file' : cleaned;
}

/// Downloads attachments into a temporary folder and removes them again.
///
/// The server sends `Cache-Control: no-store` (hospital documents), so files
/// only ever live in the app's temp directory and are deleted when the
/// preview closes and on the next app start ([clear]).
class AttachmentService {
  AttachmentService(
    this._client, {
    Future<Directory> Function()? tempDir,
    Future<void> Function(String path)? opener,
    Future<void> Function(String path)? sharer,
  }) : _tempDir = tempDir ?? getTemporaryDirectory,
       _opener = opener ?? _defaultOpen,
       _sharer = sharer ?? _defaultShare;

  final ApiClient _client;
  final Future<Directory> Function() _tempDir;
  final Future<void> Function(String path) _opener;
  final Future<void> Function(String path) _sharer;

  static Future<void> _defaultOpen(String path) async {
    final r = await OpenFilex.open(path);
    if (r.type != ResultType.done) {
      throw const AttachmentOpenException();
    }
  }

  static Future<void> _defaultShare(String path) async {
    await SharePlus.instance.share(ShareParams(files: [XFile(path)]));
  }

  Future<Directory> _folder() async {
    final root = await _tempDir();
    final dir = Directory('${root.path}/attachments');
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  /// Downloads [a] of ticket [ticketId] and returns the saved file.
  Future<File> download(int ticketId, Attachment a) async {
    final bytes = await _client.getBytes(
      '/api/tickets/$ticketId/attachments/${a.id}',
    );
    final dir = await _folder();
    final file = File('${dir.path}/${a.id}-${safeFileName(a.fileName)}');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Opens [file] with an installed app.
  Future<void> open(File file) => _opener(file.path);

  /// Opens the system share sheet ("save" / send elsewhere).
  Future<void> share(File file) => _sharer(file.path);

  /// Deletes one downloaded file.
  Future<void> discard(File file) async {
    if (file.existsSync()) await file.delete();
  }

  /// Deletes every downloaded file.
  Future<void> clear() async {
    final dir = await _folder();
    for (final e in dir.listSync()) {
      e.deleteSync(recursive: true);
    }
  }
}

/// No app could open the file.
class AttachmentOpenException implements Exception {
  const AttachmentOpenException();

  @override
  String toString() => 'برنامه‌ای برای باز کردن این فایل پیدا نشد.';
}

/// Provides the [AttachmentService].
final attachmentServiceProvider = Provider<AttachmentService>(
  (ref) => AttachmentService(ref.watch(apiClientProvider)),
);
