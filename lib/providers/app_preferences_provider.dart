import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences {
  final bool isDarkMode;
  final bool isTelugu;

  const AppPreferences({
    this.isDarkMode = true,
    this.isTelugu = false,
  });

  AppPreferences copyWith({bool? isDarkMode, bool? isTelugu}) {
    return AppPreferences(
      isDarkMode: isDarkMode ?? this.isDarkMode,
      isTelugu: isTelugu ?? this.isTelugu,
    );
  }
}

class AppPreferencesNotifier extends Notifier<AppPreferences> {
  static const _darkKey = 'pref_is_dark_mode';
  static const _teluguKey = 'pref_is_telugu';

  @override
  AppPreferences build() {
    _load();
    return const AppPreferences(isDarkMode: true, isTelugu: false);
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = AppPreferences(
      isDarkMode: prefs.getBool(_darkKey) ?? true,
      isTelugu: prefs.getBool(_teluguKey) ?? false,
    );
  }

  Future<void> toggleTheme() async {
    final next = !state.isDarkMode;
    state = state.copyWith(isDarkMode: next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_darkKey, next);
  }

  Future<void> toggleLanguage() async {
    final next = !state.isTelugu;
    state = state.copyWith(isTelugu: next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_teluguKey, next);
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferences>(
  AppPreferencesNotifier.new,
);
