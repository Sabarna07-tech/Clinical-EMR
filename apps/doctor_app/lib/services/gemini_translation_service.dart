import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:clinic_domain/models/prescription_print_payload.dart';
import 'translation_service.dart';
import 'settings_service.dart';

class GeminiTranslationService implements TranslationService {
  final Future<String?> Function() _apiKeyProvider;

  GeminiTranslationService({
    Future<String?> Function()? apiKeyProvider,
  }) : _apiKeyProvider = apiKeyProvider ?? SettingsService.getGeminiApiKey;

  @override
  Future<bool> isTranslationAvailable() async {
    final apiKey = await _apiKeyProvider();
    return apiKey != null && apiKey.trim().isNotEmpty;
  }

  String _getLanguageName(String code) {
    switch (code) {
      case 'hi':
        return 'Hindi';
      case 'bn':
        return 'Bengali';
      case 'en':
      default:
        return 'English';
    }
  }

  @override
  Future<PrescriptionPrintPayload> translatePrescriptionPayload(
      PrescriptionPrintPayload payload, String targetLanguage) async {
    
    // If English, return immediately as passthrough
    if (targetLanguage == 'en') {
      return payload;
    }

    final apiKey = await _apiKeyProvider();
    if (apiKey == null || apiKey.trim().isEmpty) {
      debugPrint('Gemini API key missing. Falling back to English payload.');
      return payload;
    }

    // Build the structural data to translate
    final requestData = {
      'language': _getLanguageName(targetLanguage),
      'medicines': payload.content.medicines.map((m) => {
        'id': m.originalName, // For mapping back
        'instruction': m.originalInstruction,
      }).toList(),
      'adviceLines': payload.content.adviceLines,
      'diagnosisSummary': payload.content.diagnosisSummary,
      'followUpNote': payload.content.followUpNote,
    };

    final prompt = '''
You are a highly accurate medical translator translating a doctor's prescription into ${requestData['language']}. 
You must return ONLY a JSON response without any markdown wrapping or backticks.

Rules:
1. Preserve medical meaning perfectly. Do not alter dosages, durations, or frequencies.
2. Only translate the instructional text and advice.
3. Return the exact same JSON structure but with the translated strings.

JSON Input structure to translate:
${jsonEncode(requestData)}

Expected Output JSON structure:
{
  "medicines": [
    {
      "id": "Must exactly match the input id",
      "instruction": "Translated instruction"
    }
  ],
  "adviceLines": ["Translated advice 1", "Translated advice 2"],
  "diagnosisSummary": "Translated diagnosis",
  "followUpNote": "Translated follow up"
}
''';

    try {
      final model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: apiKey.trim(),
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
          temperature: 0.1, // Low temperature for factual translation
        ),
      );

      final content = [Content.text(prompt)];
      
      // 10 second timeout for network call
      final response = await model.generateContent(content).timeout(const Duration(seconds: 10));
      
      if (response.text == null || response.text!.isEmpty) {
        throw Exception('Empty response from Gemini');
      }

      final parsedResponse = jsonDecode(response.text!) as Map<String, dynamic>;

      // Map translations back to the payload
      final translatedMedicinesMap = {
        for (var m in (parsedResponse['medicines'] as List? ?? []))
          m['id'] as String: m['instruction'] as String?
      };

      final translatedMedicines = payload.content.medicines.map((m) {
        return m.copyWith(
            translatedInstruction: translatedMedicinesMap[m.originalName]);
      }).toList();

      final translatedAdviceLines = (parsedResponse['adviceLines'] as List? ?? [])
          .map((e) => e.toString())
          .toList();

      final translatedDiagnosis = parsedResponse['diagnosisSummary'] as String?;
      final translatedFollowUp = parsedResponse['followUpNote'] as String?;

      return payload.copyWith(
        content: payload.content.copyWith(
          medicines: translatedMedicines,
          adviceLines: translatedAdviceLines.isNotEmpty
              ? translatedAdviceLines
              : payload.content.adviceLines,
          diagnosisSummary: translatedDiagnosis?.isNotEmpty == true
              ? translatedDiagnosis
              : payload.content.diagnosisSummary,
          followUpNote: translatedFollowUp?.isNotEmpty == true
              ? translatedFollowUp
              : payload.content.followUpNote,
        ),
      );
    } catch (e) {
      debugPrint('Translation failed: $e');
      // On any failure, safely fallback to the original payload
      return payload;
    }
  }

  @override
  Future<String> translateText(String text, String targetLanguage) async {
    if (text.trim().isEmpty || targetLanguage == 'en') return text;

    final apiKey = await _apiKeyProvider();
    if (apiKey == null || apiKey.trim().isEmpty) return text;

    try {
      final model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: apiKey.trim(),
        generationConfig: GenerationConfig(temperature: 0.1),
      );

      final prompt = 'Translate the following medical phrase to ${_getLanguageName(targetLanguage)}. Return strictly the translated text: "$text"';
      final response = await model.generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 5));
      return response.text?.trim() ?? text;
    } catch (e) {
      debugPrint('Text translation failed: $e');
      return text;
    }
  }
}
