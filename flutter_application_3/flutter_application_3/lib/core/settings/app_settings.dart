import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/tr.dart';

/// Language and light/dark choice for this device. Saved locally; nothing is sent to the server.
class AppSettings {
  const AppSettings({this.themeMode = ThemeMode.light, this.languageCode = 'en'});
  final ThemeMode themeMode;
  final String languageCode;

  bool get isArabic => languageCode == 'ar';
  Locale get locale => Locale(languageCode);

  AppSettings copyWith({ThemeMode? themeMode, String? languageCode}) =>
      AppSettings(themeMode: themeMode ?? this.themeMode, languageCode: languageCode ?? this.languageCode);
}

class AppSettingsController extends Notifier<AppSettings> {
  static const _themeKey = 'settings.theme';
  static const _langKey = 'settings.language';

  @override
  AppSettings build() {
    Future.microtask(_load);
    return const AppSettings();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final theme = p.getString(_themeKey) == 'dark' ? ThemeMode.dark : ThemeMode.light;
      final lang = p.getString(_langKey) == 'ar' ? 'ar' : 'en';
      _apply(AppSettings(themeMode: theme, languageCode: lang));
    } catch (_) {
      // Storage unavailable (e.g. private browsing): keep the defaults.
    }
  }

  void _apply(AppSettings s) {
    I18n.languageCode = s.languageCode;
    state = s;
  }

  Future<void> toggleTheme() async {
    final next = state.themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    _apply(state.copyWith(themeMode: next));
    await _save(_themeKey, next == ThemeMode.dark ? 'dark' : 'light');
  }

  Future<void> toggleLanguage() async {
    final next = state.isArabic ? 'en' : 'ar';
    _apply(state.copyWith(languageCode: next));
    await _save(_langKey, next);
  }

  Future<void> _save(String key, String value) async {
    try {
      (await SharedPreferences.getInstance()).setString(key, value);
    } catch (_) {}
  }
}

final appSettingsProvider = NotifierProvider<AppSettingsController, AppSettings>(AppSettingsController.new);
