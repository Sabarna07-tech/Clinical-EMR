import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:clinic_domain/models/staff.dart';
import '../core/api_config.dart';

class ApiDiagnosesService {
  ApiDiagnosesService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const String _sessionUserKey = 'doctor_auth_session_user';

  String get _baseUrl => '${ApiConfig.getBaseUrl()}/v1/diagnoses';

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

  /// Search for ICD-10 diagnosis codes
  Future<List<Map<String, dynamic>>> searchDiagnoses(String query) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/search').replace(queryParameters: {
      'q': query,
      'clinic_id': session.clinicId,
    });
    
    final response = await _client.get(
      uri,
      headers: _buildHeaders(session),
    );

    if (response.statusCode == 200) {
      return List<Map<String, dynamic>>.from(jsonDecode(response.body));
    } else {
      throw Exception('Failed to search diagnoses: ${response.body}');
    }
  }
}

class _AuthenticatedSession {
  const _AuthenticatedSession({required this.staffId, required this.clinicId, this.token});
  final String staffId;
  final String clinicId;
  final String? token;
}
