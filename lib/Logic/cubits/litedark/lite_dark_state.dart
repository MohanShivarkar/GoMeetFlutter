import 'package:flutter/material.dart';

import '../../../core/ui.dart';

class ThemeState {
  final ThemeData themeData;
  final bool isDark;

  const ThemeState(this.themeData, {required this.isDark});

  static ThemeState get darkTheme => ThemeState(Themes.darkTheme, isDark: true);

  static ThemeState get lightTheme => ThemeState(Themes.defaultTheme, isDark: false);
}
