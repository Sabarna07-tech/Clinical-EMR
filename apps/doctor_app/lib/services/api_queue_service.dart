import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';
import '../core/api_config.dart';
import '../core/logger.dart';

/// HTTP client for the OPD queue service (`/v1/queue`), scoped to the
/// logged-in doctor's own queue.
class ApiQueueService {
  /// Authorization + silent refresh/retry come from the shared [AuthHttpClient].
  ApiQueueService({http.Client? client}) : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;
  static const String _sessionUserKey = 'doctor_auth_session_user';

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<String> _requireDoctorId() async {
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
    if (staff.id == null || staff.id!.trim().isEmpty) {
      throw Exception('Clinic session is invalid. Please log in again.');
    }
    return staff.id!;
  }

  /// Current + next-few tokens in the logged-in doctor's own queue.
  Future<QueueNowServing> nowServing() async {
    final doctorId = await _requireDoctorId();
    final uri = Uri.parse('$_baseUrl/v1/queue/now-serving').replace(
      queryParameters: {'doctor_id': doctorId},
    );
    final response = await _client.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('API Error ${response.statusCode}: ${response.body}');
    }
    return QueueNowServing.fromMap(
      Map<String, dynamic>.from(jsonDecode(response.body) as Map),
    );
  }

  /// Call the next waiting token: waiting -> called, notifies the patient.
  Future<QueueToken> callNext(String tokenId) async {
    final uri = Uri.parse('$_baseUrl/v1/queue/tokens/$tokenId/call');
    final response = await _client.patch(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('API Error ${response.statusCode}: ${response.body}');
    }
    return QueueToken.fromMap(
      Map<String, dynamic>.from(jsonDecode(response.body) as Map),
    );
  }

  /// Advance the current token: in_service -> completed, etc.
  Future<QueueToken> updateStatus(String tokenId, String status, {String? visitId}) async {
    final uri = Uri.parse('$_baseUrl/v1/queue/tokens/$tokenId/status');
    try {
      final response = await _client.patch(
        uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'status': status,
          'visit_id': ?visitId,
        }),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('API Error ${response.statusCode}: ${response.body}');
      }
      return QueueToken.fromMap(
        Map<String, dynamic>.from(jsonDecode(response.body) as Map),
      );
    } catch (error, stackTrace) {
      AppLogger.e('ApiQueueService: updateStatus failed', error, stackTrace);
      rethrow;
    }
  }
}
