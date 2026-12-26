import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists light/dark/system theme preference across app restarts.
class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit({ThemeMode initialMode = ThemeMode.system, bool hydrate = true})
    : super(initialMode) {
    if (hydrate) {
      unawaited(_hydrate());
    }
  }

  static const _prefsKey = 'saic_theme_mode';

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      final mode = switch (saved) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => null,
      };
      if (mode != null && !isClosed && mode != state) {
        emit(mode);
      }
    } catch (_) {
      // Ignore in headless tests without SharedPreferences channel.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (!isClosed) {
      emit(mode);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, mode.name);
    } catch (_) {
      // Persistence is best-effort.
    }
  }
}
