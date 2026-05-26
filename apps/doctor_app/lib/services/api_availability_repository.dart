import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:clinic_domain/models/staff.dart';

import '../core/api_config.dart';
import '../core/logger.dart';

class ApiAvailabilityRepository {
  ApiAvailabilityRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _sessionUserKey = 'doctor_auth_session_user';

  String get _baseUrl => ApiConfig.getBaseUrl();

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

  Future<Map<String, dynamic>> getSlots(String doctorId, String date) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/doctors/$doctorId/slots').replace(
      queryParameters: {
        'clinic_id': session.clinicId,
        'date': date,
      },
    );

    try {
      final response = await _client.get(
        uri,
        headers: _buildHeaders(session),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to get slots: ${response.body}');
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('ApiAvailabilityRepository.getSlots error', e);
      rethrow;
    }
  }

  Future<List<dynamic>> getSchedule(String doctorId) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/doctors/$doctorId/schedule').replace(
      queryParameters: {
        'clinic_id': session.clinicId,
      },
    );

    try {
      final response = await _client.get(
        uri,
        headers: _buildHeaders(session),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to get schedule: ${response.body}');
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('ApiAvailabilityRepository.getSchedule error', e);
      rethrow;
    }
  }

  Future<void> updateAvailability(String doctorId, Map<String, dynamic> payload) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/doctors/$doctorId/availability');

    try {
      final response = await _client.put(
        uri,
        headers: _buildHeaders(session, includeJsonContentType: true),
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to update availability: ${response.body}');
      }
    } catch (e) {
      AppLogger.e('ApiAvailabilityRepository.updateAvailability error', e);
      rethrow;
    }
  }
}

class _AuthenticatedSession {
  const _AuthenticatedSession({required this.staffId, required this.clinicId, this.token});
  final String staffId;
  final String clinicId;
  final String? token;
}
