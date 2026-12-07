import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/tickets/attachment_service.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_models.dart';
import 'package:material_ui/material_ui.dart';

/// One attachment row: tap to preview (images in-app, PDF and other files in
/// an installed app) and a share button for saving/sending the file.
class AttachmentTile extends ConsumerStatefulWidget {
  const AttachmentTile({
    required this.ticketId,
    required this.attachment,
    super.key,
  });

  final int ticketId;
  final Attachment attachment;

  @override
  ConsumerState<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends ConsumerState<AttachmentTile> {
  bool _busy = false;

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorText(Object e) =>
      e is ApiFailure ? e.message : 'دریافت پیوست ناموفق بود.';

  Future<void> _run(Future<void> Function(File file) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final service = ref.read(attachmentServiceProvider);
    try {
      final file = await service.download(widget.ticketId, widget.attachment);
      await action(file);
    } on AttachmentOpenException catch (e) {
      _toast(e.toString());
    } on Object catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview() => _run((file) async {
    final service = ref.read(attachmentServiceProvider);
    final name = widget.attachment.fileName;
    if (isImageAttachment(name)) {
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AttachmentImagePage(file: file, title: name),
        ),
      );
      await service.discard(file);
    } else {
      // PDF and unknown types go to a system app. The temp file is removed
      // on the next start (see AttachmentService.clear).
      await service.open(file);
    }
  });

  Future<void> _share() =>
      _run((file) => ref.read(attachmentServiceProvider).share(file));

  @override
  Widget build(BuildContext context) {
    final a = widget.attachment;
    final icon = isImageAttachment(a.fileName)
        ? Icons.image_outlined
        : isPdfAttachment(a.fileName)
        ? Icons.picture_as_pdf_outlined
        : Icons.attach_file;
    return ListTile(
      key: ValueKey('attachment-${a.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(a.fileName),
      subtitle: Text(formatFileSize(a.fileSize)),
      onTap: _busy ? null : _preview,
      trailing: _busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              key: ValueKey('attachment-share-${a.id}'),
              tooltip: 'ذخیره یا اشتراک‌گذاری',
              icon: const Icon(Icons.ios_share),
              onPressed: _share,
            ),
    );
  }
}

/// Full-screen zoomable image preview.
class AttachmentImagePage extends StatelessWidget {
  const AttachmentImagePage({
    required this.file,
    required this.title,
    super.key,
  });

  final File file;
  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: InteractiveViewer(
      maxScale: 5,
      child: Center(
        child: Image.file(
          file,
          errorBuilder: (_, _, _) => const Text('نمایش این تصویر ممکن نیست.'),
        ),
      ),
    ),
  );
}
