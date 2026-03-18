import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';

class ApiAiRepository {
  ApiAiRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<Map<String, dynamic>> generateClinicalSummary({
    required String patientId,
    required String clinicId,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/ai/generate-summary');

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'patient_id': patientId, 'clinic_id': clinicId}),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: generateClinicalSummary failed - ${response.statusCode} ${response.body}',
        );

        String message = 'Unable to generate AI clinical summary.';
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map && decoded['detail'] != null) {
            message = decoded['detail'].toString();
          }
        } catch (_) {}

        throw Exception(message);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        AppLogger.e(
          'API Error: generateClinicalSummary returned invalid JSON structure',
        );
        throw Exception('Invalid AI response format.');
      }

      AppLogger.i(
        'API Success: generateClinicalSummary completed for patientId=$patientId',
      );
      return decoded;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: generateClinicalSummary request failed',
        error,
        stackTrace,
      );
      rethrow;
    }
  }
}
