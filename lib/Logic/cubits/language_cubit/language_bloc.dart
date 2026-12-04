import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
part 'language_state.dart';

class AppLanguageOption {
  final String code;
  final String label;
  final String flagAsset;

  const AppLanguageOption({
    required this.code,
    required this.label,
    required this.flagAsset,
  });
}

class LanguageCubit extends Cubit<LanguageState> {
  static const String languageCodePrefKey = 'language_code';
  static const String legacyLanguageIndexPrefKey = 'valuelangauge';

  /// Canonical list of all 8 supported languages aligned 1-to-1 with
  /// `lang/*.json` bundles and `assets/icons/L-*.png` assets.
  static const List<AppLanguageOption> supportedOptions = [
    AppLanguageOption(code: 'en', label: 'English', flagAsset: 'assets/icons/L-English.png'),
    AppLanguageOption(code: 'es', label: 'Spanish', flagAsset: 'assets/icons/L-Spanish.png'),
    AppLanguageOption(code: 'ar', label: 'Arabic', flagAsset: 'assets/icons/L-Arabic.png'),
    AppLanguageOption(code: 'hi', label: 'Hindi', flagAsset: 'assets/icons/L-Hindi-Gujarati.png'),
    AppLanguageOption(code: 'gu', label: 'Gujarati', flagAsset: 'assets/icons/L-Hindi-Gujarati.png'),
    AppLanguageOption(code: 'af', label: 'Afrikaans', flagAsset: 'assets/icons/L-Afrikaans.png'),
    AppLanguageOption(code: 'be', label: 'Bengali', flagAsset: 'assets/icons/L-Bengali.png'),
    AppLanguageOption(code: 'id', label: 'Indonesian', flagAsset: 'assets/icons/L-Indonesion.png'),
  ];

  bool _hasExplicitSelection = false;

  LanguageCubit() : super(const SelectedLanguage(Locale('en'))) {
    unawaited(loadSavedLanguage());
  }

  static int indexForCode(String code) {
    final normalized = code.trim().toLowerCase();
    final idx = supportedOptions.indexWhere((o) => o.code == normalized);
    return idx >= 0 ? idx : 0;
  }

  int get selectedIndex => indexForCode(state.locale.languageCode);

  Future<void> loadSavedLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (isClosed || _hasExplicitSelection) return;
      final savedCode = prefs.getString(languageCodePrefKey);
      if (savedCode != null && savedCode.trim().isNotEmpty) {
        final idx = indexForCode(savedCode);
        if (!isClosed && !_hasExplicitSelection) {
          emit(SelectedLanguage(Locale(supportedOptions[idx].code)));
        }
        return;
      }
      final legacyIndex = prefs.getInt(legacyLanguageIndexPrefKey);
      if (legacyIndex != null && legacyIndex >= 0 && legacyIndex < supportedOptions.length) {
        if (!isClosed && !_hasExplicitSelection) {
          emit(SelectedLanguage(Locale(supportedOptions[legacyIndex].code)));
        }
      }
    } catch (_) {}
  }

  Future<void> selectByIndex(int index) async {
    _hasExplicitSelection = true;
    final safeIndex = (index >= 0 && index < supportedOptions.length) ? index : 0;
    final option = supportedOptions[safeIndex];
    if (!isClosed) {
      emit(SelectedLanguage(Locale(option.code)));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(languageCodePrefKey, option.code);
      await prefs.setInt(legacyLanguageIndexPrefKey, safeIndex);
    } catch (_) {}
  }

  Future<void> selectByCode(String code) => selectByIndex(indexForCode(code));

  Future<void> toEnglish() => selectByCode('en');

  Future<void> toSpanish() => selectByCode('es');

  Future<void> toArabic() => selectByCode('ar');

  Future<void> toHindi() => selectByCode('hi');

  Future<void> toGujarati() => selectByCode('gu');

  Future<void> toAfrikaans() => selectByCode('af');

  Future<void> toBengali() => selectByCode('be');

  Future<void> toIndonesian() => selectByCode('id');
}
