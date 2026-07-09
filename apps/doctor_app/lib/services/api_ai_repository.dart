import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/auth_http_client.dart';
import '../core/logger.dart';

class ApiAiRepository {
  /// Authorization + silent refresh/retry come from the shared [AuthHttpClient].
  ApiAiRepository({http.Client? client}) : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  /// Uploads a recorded consultation audio file to the ambient scribe
  /// endpoint and returns the structured SOAP note JSON.
  Future<Map<String, dynamic>> scribeEncounter(String audioPath) async {
    final uri = Uri.parse('$_baseUrl/v1/ai/scribe');

    // A multipart body is a single-subscription stream: once sent it's consumed
    // and cannot be replayed. Build it from a factory so that if the first
    // attempt 401s, AuthHttpClient can refresh and re-create the request (audio
    // re-read from disk) for the retry.
    Future<http.BaseRequest> buildRequest() async {
      final request = http.MultipartRequest('POST', uri);
      request.files.add(
        await http.MultipartFile.fromPath('file', audioPath),
      );
      return request;
    }

    try {
      final streamed = await sendRetryable(_client, buildRequest);
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: scribeEncounter failed - ${response.statusCode} ${response.body}',
        );

        String message = 'Unable to scribe the recording.';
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
        throw Exception('Invalid AI scribe response format.');
      }

      AppLogger.i('API Success: scribeEncounter completed');
      return decoded;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: scribeEncounter request failed', error, stackTrace);
      rethrow;
    }
  }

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
