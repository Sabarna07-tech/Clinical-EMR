import 'package:flutter/foundation.dart';

import '../utils/prescription_translator.dart';

/// Holds the active language selection for prescription display.
///
/// Cycles through [PrescriptionTranslator.supportedLanguages] — `'en'`, `'hi'`, `'bn'`.
class PrescriptionLanguageProvider extends ChangeNotifier {
  String _langCode = 'en';

  /// The currently active language code.
  String get langCode => _langCode;

  /// Rotate to the next language in the supported list.
  void nextLanguage() {
    final langs = PrescriptionTranslator.supportedLanguages;
    final idx = langs.indexOf(_langCode);
    _langCode = langs[(idx + 1) % langs.length];
    notifyListeners();
  }

  /// Directly set language to [code]. No-op if code is unsupported.
  void setLanguage(String code) {
    if (PrescriptionTranslator.supportedLanguages.contains(code) &&
        code != _langCode) {
      _langCode = code;
      notifyListeners();
    }
  }
}
