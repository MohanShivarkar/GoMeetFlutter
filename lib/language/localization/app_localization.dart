import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'app_localization_delegate.dart';

class AppLocalizations {
  final Locale locale;
  AppLocalizations(this.locale);

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = AppLocalizationDelegate();

  Map<String, String> _localizedString = const {};

  Future<void> load() async {
    try {
      final jsonString = await rootBundle.loadString("lang/${locale.languageCode}.json");
      final Map<String, dynamic> jsonMap = json.decode(jsonString);
      _localizedString = jsonMap.map<String, String>((key, value) {
        return MapEntry(key, value.toString());
      });
    } catch (_) {
      try {
        final fallback = await rootBundle.loadString("lang/en.json");
        final Map<String, dynamic> jsonMap = json.decode(fallback);
        _localizedString = jsonMap.map<String, String>((key, value) {
          return MapEntry(key, value.toString());
        });
      } catch (_) {
        _localizedString = const {};
      }
    }
  }

  String? translate(String key) => _localizedString[key];
}
