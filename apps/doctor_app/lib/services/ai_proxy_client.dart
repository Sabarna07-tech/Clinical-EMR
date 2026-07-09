/// ai_proxy_client.dart
///
/// Thin HTTP client that routes AI calls to the backend AI-service proxy
/// instead of calling Gemini directly from the mobile app.
///
/// Feature flag: [AiProxyClient.useProxy]
/// - When `false` (current default), the app falls back to the existing
///   direct Gemini calls via [AiAssistService] / [GeminiClinicalService].
/// - When `true`, all AI calls go through the backend at [baseUrl].
///
/// To enable the proxy for local testing:
///   1. Start: `uvicorn src.main:app --reload --port 8001`
///      in backend/ai-service/
///   2. Set const useProxy = true; (or inject via env/build config)
///
/// This class is intentionally thin — structured response parsing is
/// handled by the calling service layer.
///
/// Deliberately NOT routed through the shared `AuthHttpClient`: [baseUrl] points
/// at the standalone AI microservice, which has no authentication at all (no
/// bearer token, no JWT). Attaching the app's access token here would leak it to
/// a service that neither needs nor validates it, and a 401-refresh cycle would
/// be meaningless. Revisit if the AI service ever adopts the app JWT.
library;

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class AiProxyClient {
  /// Set to `true` to route AI calls through the backend proxy.
  /// Keep `false` until the backend is deployed and tested.
  static const bool useProxy = false;

  /// Backend AI-service URL. Override via build config / env for staging/prod.
  static const String baseUrl =
      'http://10.0.2.2:8001'; // Android emulator localhost

  static Future<Map<String, dynamic>?> interpretReport({
    required String reportText,
    required String reportType,
    int? patientAge,
    String? patientGender,
  }) async {
    if (!useProxy) return null; // caller should fall back to direct Gemini
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/v1/ai/interpret-report'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(
              {
                'report_text': reportText,
                'report_type': reportType,
                'patient_age': patientAge,
                'patient_gender': patientGender,
              }..removeWhere((key, value) => value == null),
            ),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      debugPrint('[AiProxy] interpret-report failed: ${response.statusCode}');
      return null;
    } catch (e) {
      debugPrint('[AiProxy] interpret-report error: $e');
      return null;
    }
  }

  static Future<Map<String, dynamic>?> summarizeNotes({
    required String notes,
    String language = 'en',
  }) async {
    if (!useProxy) return null;
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/v1/ai/summarize-notes'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'notes': notes, 'language': language}),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('[AiProxy] summarize-notes error: $e');
      return null;
    }
  }
}
