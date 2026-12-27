import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A device-local preference, including when no patient is signed in.
class ThemePreference extends ChangeNotifier {
  static const _storageKey = 'app_theme_mode';

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _mode = switch (prefs.getString(_storageKey)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (error) {
      debugPrint('Could not load appearance preference: $error');
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_mode == mode) await prefs.setString(_storageKey, mode.name);
    } catch (error) {
      debugPrint('Could not save appearance preference: $error');
    }
  }
}
