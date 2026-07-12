/// Rule-based prescription translator.
///
/// Converts standard medical shorthand codes into human-readable instructions
/// in English, Hindi, and Bengali — entirely via local static maps (no API calls).
class PrescriptionTranslator {
  PrescriptionTranslator._();

  // ---------------------------------------------------------------------------
  // Frequency codes
  // ---------------------------------------------------------------------------
  static const Map<String, Map<String, String>> _frequencies = {
    'OD': {'en': 'Once a day', 'hi': 'दिन में एक बार', 'bn': 'দিনে একবার'},
    'BD': {'en': 'Twice a day', 'hi': 'दिन में दो बार', 'bn': 'দিনে দুবার'},
    'TDS': {
      'en': 'Three times a day',
      'hi': 'दिन में तीन बार',
      'bn': 'দিনে তিনবার',
    },
    'QID': {
      'en': 'Four times a day',
      'hi': 'दिन में चार बार',
      'bn': 'দিনে চারবার',
    },
    'SOS': {'en': 'As needed', 'hi': 'ज़रूरत पड़ने पर', 'bn': 'প্রয়োজন হলে'},
    'HS': {'en': 'At bedtime', 'hi': 'रात को सोते समय', 'bn': 'ঘুমানোর সময়'},
    'Stat': {'en': 'Immediately', 'hi': 'तुरंत', 'bn': 'তাৎক্ষণিকভাবে'},
  };

  // ---------------------------------------------------------------------------
  // Timing codes
  // ---------------------------------------------------------------------------
  static const Map<String, Map<String, String>> _timings = {
    'AC': {'en': 'Before meals', 'hi': 'खाने से पहले', 'bn': 'খাওয়ার আগে'},
    'PC': {'en': 'After meals', 'hi': 'खाने के बाद', 'bn': 'খাওয়ার পরে'},
    'HS': {'en': 'At bedtime', 'hi': 'रात को सोते समय', 'bn': 'ঘুমানোর সময়'},
    // Structured dosage builder's plain-English timing vocab (Task 2) — kept
    // alongside the AC/PC/HS shorthand above so both old data and the new
    // picker/chip values translate correctly.
    'BEFORE FOOD': {'en': 'Before food', 'hi': 'खाने से पहले', 'bn': 'খাওয়ার আগে'},
    'AFTER FOOD': {'en': 'After food', 'hi': 'खाने के बाद', 'bn': 'খাওয়ার পরে'},
    'WITH FOOD': {'en': 'With food', 'hi': 'खाने के साथ', 'bn': 'খাবারের সাথে'},
    'EMPTY STOMACH': {'en': 'Empty stomach', 'hi': 'खाली पेट', 'bn': 'খালি পেটে'},
    'BEDTIME': {'en': 'At bedtime', 'hi': 'रात को सोते समय', 'bn': 'ঘুমানোর সময়'},
    'ANYTIME': {'en': 'Anytime', 'hi': 'कभी भी', 'bn': 'যেকোনো সময়'},
  };

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Translates [frequency] and optional [timing] codes into [langCode].
  ///
  /// Supported language codes: `'en'`, `'hi'`, `'bn'`.
  ///
  /// If a code is not found in the dictionary the original code is returned
  /// as-is, so free-text entries degrade gracefully.
  ///
  /// Examples:
  /// ```dart
  /// PrescriptionTranslator.translate('BD', 'PC', 'hi')
  ///   // → "दिन में दो बार, खाने के बाद"
  ///
  /// PrescriptionTranslator.translate('OD', '', 'bn')
  ///   // → "দিনে একবার"
  /// ```
  static String translate(String frequency, String timing, String langCode) {
    final lang = langCode.isNotEmpty ? langCode : 'en';

    final freqKey = frequency.trim().toUpperCase();
    final timingKey = timing.trim().toUpperCase();

    final freqText = _frequencies[freqKey]?[lang] ?? frequency;
    final timingText = timingKey.isNotEmpty
        ? (_timings[timingKey]?[lang] ?? timing)
        : '';

    if (timingText.isEmpty) return freqText;
    return '$freqText, $timingText';
  }

  /// Returns the translated label for [frequency] code only.
  static String translateFrequency(String frequency, String langCode) =>
      translate(frequency, '', langCode);

  /// Returns the translated label for [timing] code only.
  static String translateTiming(String timing, String langCode) {
    final lang = langCode.isNotEmpty ? langCode : 'en';
    final key = timing.trim().toUpperCase();
    return _timings[key]?[lang] ?? timing;
  }

  /// List of supported language codes.
  static const List<String> supportedLanguages = ['en', 'hi', 'bn'];

  /// Human-readable labels for the language picker.
  static const Map<String, String> languageLabels = {
    'en': 'English',
    'hi': 'हिंदी',
    'bn': 'বাংলা',
  };
}
