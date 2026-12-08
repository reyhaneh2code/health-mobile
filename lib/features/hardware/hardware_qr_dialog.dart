import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:hdashboard/features/hardware/hardware_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

/// Shows the QR label of a device with a share button for printing.
Future<void> showHardwareQr(
  BuildContext context, {
  required int id,
  required String name,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _QrDialog(id: id, name: name),
  );
}

class _QrDialog extends StatefulWidget {
  const _QrDialog({required this.id, required this.name});

  final int id;
  final String name;

  @override
  State<_QrDialog> createState() => _QrDialogState();
}

class _QrDialogState extends State<_QrDialog> {
  final GlobalKey _key = GlobalKey();

  Future<void> _share() async {
    final boundary =
        _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 4);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/hardware-${widget.id}-label.png');
    await file.writeAsBytes(bytes.buffer.asUint8List());
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('برچسب QR'),
      content: RepaintBoundary(
        key: _key,
        child: ColoredBox(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QrImageView(
                  data: HardwareLabel.encode(widget.id),
                  size: 220,
                ),
                Text(
                  widget.name,
                  style: const TextStyle(color: Colors.black),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('بستن'),
        ),
        FilledButton.icon(
          onPressed: () => unawaited(_share()),
          icon: const Icon(Icons.share),
          label: const Text('اشتراک'),
        ),
      ],
    );
  }
}
