import 'dart:convert';

import 'package:clinic_domain/models/staff.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';

class ApiAuthRepository {
  /// Deliberately NOT the shared [AuthHttpClient]: this repository owns login and
  /// the `/v1/auth/refresh` call that the client itself issues on a 401. Routing
  /// it through the client would recurse.
  ApiAuthRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<ClinicStaff> registerDoctor(Map<String, dynamic> payload) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/doctor/register');

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: registerDoctor failed - ${response.statusCode} ${response.body}',
        );

        String message = 'Unable to register clinic. Please try again.';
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
        throw Exception('Invalid server response.');
      }

      final staff = ClinicStaff.fromMap(decoded);
      if (staff.clinicId.trim().isEmpty ||
          staff.clinicId == '00000000-0000-0000-0000-000000000000') {
        throw Exception(
          'Registration incomplete: clinic_id missing from server response.',
        );
      }

      AppLogger.i(
        'API Success: registerDoctor completed for phone=${staff.phone}, clinicId=${staff.clinicId}',
      );
      return staff;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: registerDoctor request failed',
        error,
        stackTrace,
      );
      rethrow;
    }
  }
}
