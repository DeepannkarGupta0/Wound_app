import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n/app_language.dart';

/// Small settings that are not medical data: language and voice options.
/// (Medical data lives only in the encrypted database.)
class AppPreferences {
  AppPreferences(this._prefs);

  final SharedPreferences _prefs;

  static const _languageKey = 'language';
  static const _voiceEnabledKey = 'voice_enabled';
  static const _voiceSlowKey = 'voice_slow';

  static Future<AppPreferences> load() async => AppPreferences(await SharedPreferences.getInstance());

  /// Null until the user has chosen a language for the first time.
  AppLanguage? get language {
    final code = _prefs.getString(_languageKey);
    return code == null ? null : AppLanguage.fromCode(code);
  }

  Future<void> setLanguage(AppLanguage language) => _prefs.setString(_languageKey, language.code);

  bool get voiceEnabled => _prefs.getBool(_voiceEnabledKey) ?? true;
  Future<void> setVoiceEnabled(bool value) => _prefs.setBool(_voiceEnabledKey, value);

  bool get voiceSlow => _prefs.getBool(_voiceSlowKey) ?? true;
  Future<void> setVoiceSlow(bool value) => _prefs.setBool(_voiceSlowKey, value);
}
