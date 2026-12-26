import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hdashboard/core/i18n/digits.dart';
import 'package:hdashboard/core/network/api_failure.dart';
import 'package:hdashboard/features/tickets/attachment_service.dart';
import 'package:hdashboard/features/tickets/ticket_detail_page.dart';
import 'package:hdashboard/features/tickets/ticket_repository.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Same rules as the web form: at most 5 files of at most 5 MB.
const maxAttachments = 5;
const int maxAttachmentBytes = 5 * 1024 * 1024;
const allowedAttachmentExtensions = ['jpg', 'jpeg', 'png', 'pdf', 'zip', 'rar'];

/// A file chosen on the device, ready to upload.
class PickedAttachment {
  const PickedAttachment({
    required this.path,
    required this.name,
    required this.size,
  });

  final String path;
  final String name;
  final int size;
}

/// Why a file cannot be uploaded, in Persian, or null when it is fine.
/// [alreadyAttached] counts files on the ticket plus files queued before.
String? validateAttachment(PickedAttachment f, {required int alreadyAttached}) {
  if (alreadyAttached >= maxAttachments) {
    return Digits.toPersian('حداکثر $maxAttachments پیوست مجاز است.');
  }
  if (!allowedAttachmentExtensions.contains(fileExtension(f.name))) {
    return 'نوع فایل «${f.name}» مجاز نیست '
        '(${allowedAttachmentExtensions.join('، ')}).';
  }
  if (f.size > maxAttachmentBytes) {
    return 'حجم «${f.name}» بیشتر از ۵ مگابایت است.';
  }
  return null;
}

/// Persian text for a failed upload (`POST /tickets/{id}/attachments`).
///
/// 422 carries either a validation error on `file` or a plain `message`
/// (ticket closed / five-attachment limit).
String attachmentFailureText(ApiFailure e) {
  if (e.statusCode == 405 || e.statusCode == 404) {
    return 'ارسال پیوست ممکن نیست (تیکت پیدا نشد یا دسترسی ندارید).';
  }
  if (e.kind == ApiFailureKind.forbidden) {
    return 'اجازه افزودن پیوست به این تیکت را ندارید.';
  }
  final field = e.fieldError('file');
  if (field != null) return field;
  final raw = e.serverMessage ?? '';
  if (raw.contains('maximum')) {
    return Digits.toPersian('حداکثر $maxAttachments پیوست مجاز است.');
  }
  if (raw.contains('Closed')) return 'تیکت بسته شده و پیوست نمی‌پذیرد.';
  return e.message;
}

/// Where files come from. Replaced by a fake in tests.
abstract class AttachmentPicker {
  /// Takes a photo; null when cancelled.
  Future<PickedAttachment?> camera();

  /// Picks photos from the gallery.
  Future<List<PickedAttachment>> gallery();

  /// Picks documents and archives.
  Future<List<PickedAttachment>> files();
}

/// Photos are downscaled (1920 px, JPEG quality 80) by the picker itself,
/// which keeps a phone photo well below the 5 MB limit.
class DevicePicker implements AttachmentPicker {
  final _images = ImagePicker();

  Future<PickedAttachment> _from(XFile x) async => PickedAttachment(
    path: x.path,
    name: x.name,
    size: await File(x.path).length(),
  );

  @override
  Future<PickedAttachment?> camera() async {
    final x = await _images.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1920,
      maxHeight: 1920,
    );
    return x == null ? null : _from(x);
  }

  @override
  Future<List<PickedAttachment>> gallery() async {
    final xs = await _images.pickMultiImage(
      imageQuality: 80,
      maxWidth: 1920,
      maxHeight: 1920,
      limit: maxAttachments,
    );
    return [for (final x in xs) await _from(x)];
  }

  @override
  Future<List<PickedAttachment>> files() async {
    final r = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedAttachmentExtensions,
    );
    return [
      for (final f in r)
        if (f.path != null)
          PickedAttachment(
            path: f.path!,
            name: f.name,
            size: (await f.length()) ?? 0,
          ),
    ];
  }
}

final attachmentPickerProvider = Provider<AttachmentPicker>(
  (ref) => DevicePicker(),
);

/// Upload card on the ticket page: camera, gallery and file buttons, a
/// progress bar with cancel. Not shown on a closed ticket.
class AttachmentUploader extends ConsumerStatefulWidget {
  const AttachmentUploader({
    required this.ticketId,
    required this.existingCount,
    super.key,
  });

  final int ticketId;
  final int existingCount;

  @override
  ConsumerState<AttachmentUploader> createState() => _AttachmentUploaderState();
}

class _AttachmentUploaderState extends ConsumerState<AttachmentUploader> {
  CancelToken? _cancel;
  double? _progress;
  String? _current;

  bool get _busy => _cancel != null;

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pick(Future<List<PickedAttachment>> Function() source) async {
    if (_busy) return;
    final List<PickedAttachment> picked;
    try {
      picked = await source();
    } on Object {
      _toast('انتخاب فایل ناموفق بود.');
      return;
    }
    await _uploadAll(picked);
  }

  Future<void> _uploadAll(List<PickedAttachment> picked) async {
    if (picked.isEmpty) return;
    final repo = ref.read(ticketRepositoryProvider);
    var count = widget.existingCount;
    final cancel = CancelToken();
    setState(() => _cancel = cancel);
    var sent = 0;
    try {
      for (final f in picked) {
        final problem = validateAttachment(f, alreadyAttached: count);
        if (problem != null) {
          _toast(problem);
          continue;
        }
        if (mounted) {
          setState(() {
            _current = f.name;
            _progress = 0;
          });
        }
        await repo.uploadAttachment(
          widget.ticketId,
          path: f.path,
          fileName: f.name,
          cancelToken: cancel,
          onProgress: (s, t) {
            if (mounted && t > 0) setState(() => _progress = s / t);
          },
        );
        count++;
        sent++;
      }
      if (sent > 0) {
        _toast(Digits.toPersian('$sent پیوست ارسال شد.'));
      }
    } on ApiFailure catch (e) {
      if (cancel.isCancelled) {
        _toast('ارسال لغو شد.');
      } else {
        _toast(attachmentFailureText(e));
      }
    } on Object {
      _toast(cancel.isCancelled ? 'ارسال لغو شد.' : 'ارسال پیوست ناموفق بود.');
    } finally {
      if (mounted) {
        setState(() {
          _cancel = null;
          _progress = null;
          _current = null;
        });
      }
      if (sent > 0) {
        ref.invalidate(ticketDetailProvider(widget.ticketId));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final picker = ref.watch(attachmentPickerProvider);
    final full = widget.existingCount >= maxAttachments;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_busy) ...[
          Text(
            _current == null ? 'در حال ارسال…' : 'در حال ارسال «$_current»',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            key: const ValueKey('upload-progress'),
            value: _progress,
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const ValueKey('upload-cancel'),
              onPressed: () => _cancel?.cancel(),
              child: const Text('لغو'),
            ),
          ),
        ] else
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('pick-camera'),
                onPressed: full
                    ? null
                    : () => _pick(() async {
                        final f = await picker.camera();
                        return f == null ? const [] : [f];
                      }),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('دوربین'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('pick-gallery'),
                onPressed: full ? null : () => _pick(picker.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('گالری'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('pick-file'),
                onPressed: full ? null : () => _pick(picker.files),
                icon: const Icon(Icons.attach_file),
                label: const Text('فایل'),
              ),
            ],
          ),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              Digits.toPersian('حداکثر $maxAttachments پیوست مجاز است.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
