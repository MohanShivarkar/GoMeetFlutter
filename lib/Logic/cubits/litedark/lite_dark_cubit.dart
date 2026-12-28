import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'lite_dark_state.dart';

enum ThemeEvent { toggleDark, toggleLight, followSystem }

class ThemeBloc extends Cubit<ThemeState> {
  static const String themePrefKey = "ThemeData";
  bool _hasExplicitSelection = false;

  ThemeBloc() : super(ThemeState.lightTheme) {
    unawaited(loadSavedTheme());
  }

  static bool _systemPrefersDark() {
    try {
      return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
    } catch (_) {
      return false;
    }
  }

  Future<void> loadSavedTheme() async {
    try {
      final value = await getTheme();
      if (isClosed || _hasExplicitSelection) return;
      if (value == "dark") {
        emit(ThemeState.darkTheme);
      } else if (value == "lite") {
        emit(ThemeState.lightTheme);
      } else if (value == "system") {
        emit(_systemPrefersDark() ? ThemeState.darkTheme : ThemeState.lightTheme);
      } else {
        // Respect OS dark-mode preference on first visit while keeping light fallback.
        emit(_systemPrefersDark() ? ThemeState.darkTheme : ThemeState.lightTheme);
      }
    } catch (_) {}
  }

  Future<void> setDarkMode(bool isDark) async {
    _hasExplicitSelection = true;
    if (!isClosed) {
      emit(isDark ? ThemeState.darkTheme : ThemeState.lightTheme);
    }
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(themePrefKey, isDark ? "dark" : "lite");
    } catch (_) {}
  }

  Future<void> followSystemTheme() async {
    _hasExplicitSelection = true;
    if (!isClosed) {
      emit(_systemPrefersDark() ? ThemeState.darkTheme : ThemeState.lightTheme);
    }
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(themePrefKey, "system");
    } catch (_) {}
  }

  Future<void> addTheme(ThemeEvent event) {
    switch (event) {
      case ThemeEvent.toggleDark:
        return setDarkMode(true);
      case ThemeEvent.toggleLight:
        return setDarkMode(false);
      case ThemeEvent.followSystem:
        return followSystemTheme();
    }
  }
}

Future<String?> getTheme() async {
  final preferences = await SharedPreferences.getInstance();
  return preferences.getString(ThemeBloc.themePrefKey);
}
