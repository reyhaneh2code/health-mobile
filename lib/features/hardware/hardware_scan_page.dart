import 'dart:async';

import 'package:hdashboard/features/hardware/hardware_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Camera scanner; pops with the interpreted [ScanResult].
class HardwareScanPage extends StatefulWidget {
  const HardwareScanPage({super.key});

  @override
  State<HardwareScanPage> createState() => _HardwareScanPageState();
}

class _HardwareScanPageState extends State<HardwareScanPage> {
  final _controller = MobileScannerController();
  var _done = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final result = HardwareLabel.parse(b.rawValue ?? '');
      if (result != null) {
        _done = true;
        Navigator.of(context).pop(result);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('اسکن برچسب'),
        actions: [
          IconButton(
            tooltip: 'چراغ قوه',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: _controller.toggleTorch,
          ),
        ],
      ),
      body: MobileScanner(
        controller: _controller,
        onDetect: _onDetect,
        errorBuilder: (context, error) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'دسترسی به دوربین ممکن نیست. اجازه دوربین را در تنظیمات '
              'گوشی فعال کنید.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
