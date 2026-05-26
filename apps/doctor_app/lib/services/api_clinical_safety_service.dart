import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:clinic_domain/models/staff.dart';
import '../core/api_config.dart';

class ApiClinicalSafetyService {
  ApiClinicalSafetyService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const String _sessionUserKey = 'doctor_auth_session_user';

  String get _baseUrl => '${ApiConfig.getBaseUrl()}/v1/safety';

  Future<_AuthenticatedSession> _requireSession() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = prefs.getString(_sessionUserKey);
    if (encoded == null || encoded.trim().isEmpty) {
      throw Exception('Clinic session is missing. Please log in again.');
    }
    final decoded = jsonDecode(encoded);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Clinic session is invalid. Please log in again.');
    }
    final staff = ClinicStaff.fromMap(decoded);
    if (staff.id == null || staff.id!.trim().isEmpty || staff.clinicId.trim().isEmpty) {
      throw Exception('Clinic session is invalid. Please log in again.');
    }
    const secureStorage = FlutterSecureStorage();
    final token = await secureStorage.read(key: 'jwt_token');
    return _AuthenticatedSession(staffId: staff.id!, clinicId: staff.clinicId, token: token);
  }

  Map<String, String> _buildHeaders(_AuthenticatedSession session, {bool includeJsonContentType = false}) {
    return {
      if (includeJsonContentType) 'Content-Type': 'application/json',
      if (session.token != null) 'Authorization': 'Bearer ${session.token}',
      'X-Staff-Id': session.staffId,
      'X-Clinic-Id': session.clinicId,
    };
  }

  /// Add a patient allergy
  Future<Map<String, dynamic>> addPatientAllergy({
    required String patientId,
    required String allergen,
    required String severity,
    String? reaction,
  }) async {
    final session = await _requireSession();
    final response = await _client.post(
      Uri.parse('$_baseUrl/patient/$patientId/allergies'),
      headers: _buildHeaders(session, includeJsonContentType: true),
      body: jsonEncode({
        'clinic_id': session.clinicId,
        'allergen': allergen,
        'severity': severity,
        if (reaction != null && reaction.isNotEmpty) 'reaction': reaction,
      }),
    );

    if (response.statusCode == 201) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to add allergy: ${response.body}');
    }
  }

  /// Remove a patient allergy
  Future<void> removePatientAllergy({
    required String patientId,
    required String allergyId,
  }) async {
    final session = await _requireSession();
    final response = await _client.delete(
      Uri.parse('$_baseUrl/patient/$patientId/allergies/$allergyId'),
      headers: _buildHeaders(session),
    );

    if (response.statusCode != 204) {
      throw Exception('Failed to remove allergy: ${response.body}');
    }
  }

  /// Check prescription safety (allergies and drug interactions)
  Future<Map<String, dynamic>> checkPrescriptionSafety({
    required String patientId,
    required List<Map<String, dynamic>> medicines,
  }) async {
    final session = await _requireSession();
    final response = await _client.post(
      Uri.parse('$_baseUrl/check-prescription'),
      headers: _buildHeaders(session, includeJsonContentType: true),
      body: jsonEncode({
        'clinic_id': session.clinicId,
        'patient_id': patientId,
        'medicines': medicines,
      }),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Failed to check prescription safety: ${response.body}');
    }
  }
}

class _AuthenticatedSession {
  const _AuthenticatedSession({required this.staffId, required this.clinicId, this.token});
  final String staffId;
  final String clinicId;
  final String? token;
}
