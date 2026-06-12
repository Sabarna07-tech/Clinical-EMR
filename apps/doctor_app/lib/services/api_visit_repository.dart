import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    as flutter_secure_storage;

import '../core/api_config.dart';
import '../core/logger.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/visit.dart';

class ApiVisitRepository {
  ApiVisitRepository({http.Client? client}) : _client = client ?? http.Client();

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
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString('doctor_auth_session_user');
      String? token;
      if (encoded != null && encoded.trim().isNotEmpty) {
        try {
          final secureStorage =
              const flutter_secure_storage.FlutterSecureStorage();
          token = await secureStorage.read(key: 'jwt_token');
        } catch (_) {}
      }

      final headers = {'Content-Type': 'application/json'};
      if (token != null) {
        headers['Authorization'] = 'Bearer $token';
        headers['X-Clinic-Id'] = resolvedClinicId;
        headers['X-Staff-Id'] = doctorId;
      }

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
