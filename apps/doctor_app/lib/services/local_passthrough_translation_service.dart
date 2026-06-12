import 'package:clinic_domain/models/prescription_print_payload.dart';
import 'translation_service.dart';

/// The default baseline offline Translation service.
/// This acts as a reliable pass-through. If translation systems are down, 
/// or completely offline with no local ML translation available,
/// this simply returns the English payload so the clinic's workflow is never blocked.
class LocalPassthroughTranslationService implements TranslationService {
  
  @override
  Future<bool> isTranslationAvailable() async {
    // Currently acting as an English-only stub offline. 
    // True implementations would check model downloads etc.
    return false; 
  }

  @override
  Future<PrescriptionPrintPayload> translatePrescriptionPayload(
    PrescriptionPrintPayload payload, 
    String targetLanguage
  ) async {
    // Return original payload unchanged.
    return payload;
  }

  @override
  Future<String> translateText(String original, String targetLanguage) async {
    return original;
  }
}
