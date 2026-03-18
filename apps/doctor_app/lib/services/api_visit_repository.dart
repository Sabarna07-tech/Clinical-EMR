import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../models/medicine.dart';
import '../models/visit.dart';

class ApiVisitRepository {
  ApiVisitRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? _sessionClinicId;

  String get _baseUrl => ApiConfig.getBaseUrl();

  void updateSession({String? clinicId}) {
    if (clinicId == null || clinicId.trim().isEmpty || clinicId == '00000000-0000-0000-0000-000000000000') {
      _sessionClinicId = null;
      return;
    }
    _sessionClinicId = clinicId;
  }

  Future<bool> createVisit({
    required Visit visit,
    required String doctorId,
    required List<Medicine> prescriptions,
    String? clinicId,
  }) async {
    final resolvedClinicId = clinicId ?? _sessionClinicId;
    if (resolvedClinicId == null || resolvedClinicId.trim().isEmpty) {
      print('[ApiVisitRepository] ERROR: createVisit skipped — clinicId is null or empty');
      return false;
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

    print('[ApiVisitRepository] createVisit payload: $payload');

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        print('[ApiVisitRepository] createVisit failed: ${response.statusCode} ${response.body}');
      }
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      print('[ApiVisitRepository] createVisit exception: $e');
      return false;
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
