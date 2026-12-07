import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Persists the chosen theme mode (`system`, `light` or `dark`).
abstract class ThemeModeStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// Secure-storage backed store (no extra storage dependency, as for the
/// server address).
class SecureThemeModeStore implements ThemeModeStore {
  SecureThemeModeStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'theme_mode';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String value) async {
    try {
      await _storage.write(key: _key, value: value);
    } on Object {
      // A storage failure must not break switching the theme.
    }
  }
}

/// In-memory store for tests.
class MemoryThemeModeStore implements ThemeModeStore {
  MemoryThemeModeStore([this._value]);
  String? _value;

  @override
  Future<String?> read() async => _value;

  @override
  Future<void> write(String value) async => _value = value;
}

final themeModeStoreProvider = Provider<ThemeModeStore>(
  (ref) => SecureThemeModeStore(),
);

/// Parses a stored value; anything unknown means follow the system.
ThemeMode parseThemeMode(String? value) => ThemeMode.values.firstWhere(
  (m) => m.name == value,
  orElse: () => ThemeMode.system,
);

/// Current theme mode; loads the stored choice right after start.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    unawaited(_load());
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final stored = await ref.read(themeModeStoreProvider).read();
    // A choice made while loading wins over the stored one.
    if (!_touched) state = parseThemeMode(stored);
  }

  bool _touched = false;

  Future<void> set(ThemeMode mode) async {
    _touched = true;
    state = mode;
    await ref.read(themeModeStoreProvider).write(mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
