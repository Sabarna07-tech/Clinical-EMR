import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/auth_http_client.dart';
import '../core/logger.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/visit.dart';

class ApiVisitRepository {
  /// Authorization + silent refresh/retry come from the shared [AuthHttpClient].
  ApiVisitRepository({http.Client? client}) : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;
  String? _sessionClinicId;

  String get _baseUrl => ApiConfig.getBaseUrl();

  void updateSession({String? clinicId}) {
    if (clinicId == null ||
        clinicId.trim().isEmpty ||
        clinicId == '00000000-0000-0000-0000-000000000000') {
      _sessionClinicId = null;
      return;
    }
    _sessionClinicId = clinicId;
  }

  Future<Map<String, dynamic>?> createVisit({
    required Visit visit,
    required String doctorId,
    required List<Medicine> prescriptions,
    String? clinicId,
  }) async {
    final resolvedClinicId = clinicId ?? _sessionClinicId;
    if (resolvedClinicId == null || resolvedClinicId.trim().isEmpty) {
      AppLogger.e(
        '[ApiVisitRepository] createVisit skipped: clinicId is null or empty',
      );
      return null;
    }

    final uri = Uri.parse('$_baseUrl/v1/visits');

    final payload = <String, dynamic>{
      'clinic_id': resolvedClinicId,
      'patient_id': visit.patientId.toString(),
      'doctor_id': doctorId,
      'visit_date': _normalizeVisitDate(visit.date),
      'chief_complaint': visit.symptoms,
      'diagnosis': visit.diagnosis,
      'notes': visit.notes,
    };

    AppLogger.i('[ApiVisitRepository] createVisit payload: $payload');

    try {
      // Authorization is attached by AuthHttpClient. These are tenant-routing
      // headers, not auth, so they no longer hang off the presence of a token.
      final headers = {
        'Content-Type': 'application/json',
        'X-Clinic-Id': resolvedClinicId,
        'X-Staff-Id': doctorId,
      };

      final response = await _client.post(
        uri,
        headers: headers,
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          '[ApiVisitRepository] createVisit failed: ${response.statusCode} ${response.body}',
        );
        return null;
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('[ApiVisitRepository] createVisit exception', e);
      return null;
    }
  }

  String _normalizeVisitDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final year = parsed.year.toString().padLeft(4, '0');
    final month = parsed.month.toString().padLeft(2, '0');
    final day = parsed.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
