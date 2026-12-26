import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists English (`en`) / Bangla (`bn`) locale preference across restarts.
class LocaleCubit extends Cubit<Locale> {
  LocaleCubit({Locale initialLocale = const Locale('en'), bool hydrate = true})
    : super(initialLocale) {
    if (hydrate) {
      unawaited(_hydrate());
    }
  }

  static const _prefsKey = 'saic_locale_code';

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_prefsKey);
      if ((code == 'en' || code == 'bn') && !isClosed && code != state.languageCode) {
        emit(Locale(code!));
      }
    } catch (_) {
      // Ignore in headless tests without SharedPreferences channel.
    }
  }

  Future<void> setLocale(Locale locale) async {
    final code = locale.languageCode == 'bn' ? 'bn' : 'en';
    if (!isClosed) {
      emit(Locale(code));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, code);
    } catch (_) {
      // Persistence is best-effort.
    }
  }

  Future<void> toggleLanguage() => setLocale(
    state.languageCode == 'bn' ? const Locale('en') : const Locale('bn'),
  );
}
