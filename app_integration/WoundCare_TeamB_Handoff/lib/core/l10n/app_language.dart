/// The four language modes WoundCare supports.
enum AppLanguage {
  english(code: 'en', nativeName: 'English', englishHint: 'English'),
  hindi(code: 'hi', nativeName: 'हिन्दी', englishHint: 'Hindi'),
  hinglish(code: 'hi-Latn', nativeName: 'Hinglish', englishHint: 'Hindi in English letters'),
  chhattisgarhi(code: 'hne', nativeName: 'छत्तीसगढ़ी', englishHint: 'Chhattisgarhi');

  const AppLanguage({required this.code, required this.nativeName, required this.englishHint});

  /// Stable storage code (BCP-47 style; 'hne' is the ISO code for Chhattisgarhi).
  final String code;

  /// The language's name written in that language — what users recognise.
  final String nativeName;

  /// Short English description, useful for ASHA workers or family helping.
  final String englishHint;

  /// Looks up a saved code; falls back to English if it is missing or unknown.
  static AppLanguage fromCode(String? code) => values.firstWhere((l) => l.code == code, orElse: () => english);
}
