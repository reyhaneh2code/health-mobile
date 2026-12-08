import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hdashboard/core/config/server_url.dart';
import 'package:hdashboard/core/security/secure_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('SecureScreen toggles FLAG_SECURE with its lifetime', (t) async {
    final calls = <bool>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('ir.abharhealth.hdashboard/secure'),
          (c) async {
            calls.add(c.arguments as bool);
            return null;
          },
        );
    await t.pumpWidget(
      const MaterialApp(home: SecureScreen(child: Text('x'))),
    );
    expect(calls, [true]);
    await t.pumpWidget(const MaterialApp(home: Text('y')));
    expect(calls, [true, false]);
  });

  group('isCleartextAllowed', () {
    test('https always allowed', () {
      expect(isCleartextAllowed('https://h.ir'), isTrue);
    });
    test('internal http allowed', () {
      for (final u in [
        'http://10.0.0.5:8000',
        'http://192.168.1.2',
        'http://172.20.1.1',
        'http://localhost:8000',
        'http://127.0.0.1',
        'http://dashboard',
        'http://srv.local',
      ]) {
        expect(isCleartextAllowed(u), isTrue, reason: u);
      }
    });
    test('public http rejected', () {
      for (final u in [
        'http://h.ir',
        'http://8.8.8.8',
        'http://172.32.0.1',
        'http://example.com:8000',
      ]) {
        expect(isCleartextAllowed(u), isFalse, reason: u);
      }
    });
  });
}
