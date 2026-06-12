import 'package:clinic_domain/models/prescription_print_payload.dart';

/// Clean interface for translating clinic payloads off-main-thread.
abstract class TranslationService {
  /// Checks if translation features are structurally available
  /// Enables UI rendering choices (e.g. show/hide language overrides).
  Future<bool> isTranslationAvailable();

  /// Pass the un-translated English payload in. If the target language matches, 
  /// translations are resolved and a NEW payload is returned preserving English as the backend source of truth.
  Future<PrescriptionPrintPayload> translatePrescriptionPayload(
    PrescriptionPrintPayload payload, 
    String targetLanguage
  );

  /// Utility for direct text replacement when needed externally
  Future<String> translateText(String original, String targetLanguage);
}
