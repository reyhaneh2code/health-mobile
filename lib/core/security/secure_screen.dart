import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _channel = MethodChannel('ir.abharhealth.hdashboard/secure');

/// Wrap sensitive pages (HR, personal data) in this widget: while it is on
/// screen the window gets `FLAG_SECURE`, blocking screenshots and the
/// recents-thumbnail. Reference counted so nested/overlapping pages are safe.
class SecureScreen extends StatefulWidget {
  const SecureScreen({required this.child, super.key});

  final Widget child;

  @override
  State<SecureScreen> createState() => _SecureScreenState();
}

int _active = 0;

Future<void> _apply() async {
  try {
    await _channel.invokeMethod<void>('setSecure', _active > 0);
  } on MissingPluginException {
    // Not running on Android (tests, other platforms).
  } on PlatformException {
    // Best effort.
  }
}

class _SecureScreenState extends State<SecureScreen> {
  @override
  void initState() {
    super.initState();
    _active++;
    unawaited(_apply());
  }

  @override
  void dispose() {
    _active--;
    unawaited(_apply());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
