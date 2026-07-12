import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clinic_domain/models/staff.dart';

import '../core/api_client.dart';
import '../core/api_config.dart';
import '../core/logger.dart';

class ApiPrescriptionRepository {
  /// Authorization + silent refresh/retry come from the shared [AuthHttpClient].
  ApiPrescriptionRepository({http.Client? client})
    : _client = client ?? sharedAuthHttpClient;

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
    if (staff.id == null ||
        staff.id!.trim().isEmpty ||
        staff.clinicId.trim().isEmpty) {
      throw Exception('Clinic session is invalid. Please log in again.');
    }

    return _AuthenticatedSession(
      staffId: staff.id!,
      clinicId: staff.clinicId,
    );
  }

  Map<String, String> _buildHeaders(
    _AuthenticatedSession session, {
    bool includeJsonContentType = false,
  }) {
    return {
      if (includeJsonContentType) 'Content-Type': 'application/json',
      'X-Staff-Id': session.staffId,
      'X-Clinic-Id': session.clinicId,
    };
  }

  Future<Map<String, dynamic>> createPrescription(
    Map<String, dynamic> payload,
  ) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/');

    try {
      final response = await _client.post(
        uri,
        headers: _buildHeaders(session, includeJsonContentType: true),
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to create prescription: ${response.body}');
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('ApiPrescriptionRepository.createPrescription error', e);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> signPrescription(String orderId) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/$orderId/sign');

    try {
      final response = await _client.patch(
        uri,
        headers: _buildHeaders(session, includeJsonContentType: true),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to sign prescription: ${response.body}');
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('ApiPrescriptionRepository.signPrescription error', e);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> checkSafety(Map<String, dynamic> payload) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/safety/check-prescription');

    try {
      final response = await _client.post(
        uri,
        headers: _buildHeaders(session, includeJsonContentType: true),
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to check safety: ${response.body}');
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('ApiPrescriptionRepository.checkSafety error', e);
      rethrow;
    }
  }

  /// The doctor's most-prescribed medicines, each with their modal
  /// dose/frequency/duration/route/timing/quantity regimen for that drug.
  Future<List<Map<String, dynamic>>> getFrequentMedicines({int limit = 10}) async {
    final session = await _requireSession();
    final uri = Uri.parse(
      '$_baseUrl/v1/prescriptions/frequent',
    ).replace(queryParameters: {'limit': '$limit'});
    return _getList(uri, session, 'getFrequentMedicines');
  }

  Future<List<Map<String, dynamic>>> listFavoriteMedicines() async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/favorites');
    return _getList(uri, session, 'listFavoriteMedicines');
  }

  Future<Map<String, dynamic>> starFavoriteMedicine(
    Map<String, dynamic> payload,
  ) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/favorites');
    try {
      final response = await _client.post(
        uri,
        headers: _buildHeaders(session, includeJsonContentType: true),
        body: jsonEncode(payload),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to star favorite: ${response.body}');
      }
      return jsonDecode(response.body);
    } catch (e) {
      AppLogger.e('ApiPrescriptionRepository.starFavoriteMedicine error', e);
      rethrow;
    }
  }

  Future<void> unstarFavoriteMedicine(String favoriteId) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/favorites/$favoriteId');
    try {
      final response = await _client.delete(
        uri,
        headers: _buildHeaders(session),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Failed to unstar favorite: ${response.body}');
      }
    } catch (e) {
      AppLogger.e('ApiPrescriptionRepository.unstarFavoriteMedicine error', e);
      rethrow;
    }
  }

  /// Clinic-wide + this doctor's own server-synced Rx templates.
  Future<List<Map<String, dynamic>>> listPrescriptionTemplates() async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/templates');
    return _getList(uri, session, 'listPrescriptionTemplates');
  }

  /// The patient's most recent prescription orders (most recent first), used
  /// to drive a client-side "repeat last Rx" one-tap before a visit exists
  /// server-side (the dedicated POST /repeat-last endpoint clones into a
  /// draft attached to an *existing* visit, which this screen doesn't have
  /// yet — the visit/order are only created together on Save).
  Future<List<Map<String, dynamic>>> getRecentPrescriptions(
    String patientId, {
    int limit = 1,
  }) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/prescriptions/').replace(
      queryParameters: {'patient_id': patientId, 'limit': '$limit'},
    );
    return _getList(uri, session, 'getRecentPrescriptions');
  }

  Future<List<Map<String, dynamic>>> _getList(
    Uri uri,
    _AuthenticatedSession session,
    String callerName,
  ) async {
    try {
      final response = await _client.get(uri, headers: _buildHeaders(session));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e('ApiPrescriptionRepository.$callerName failed - ${response.statusCode}');
        return [];
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return [];
      return decoded.whereType<Map<String, dynamic>>().toList();
    } catch (e, stackTrace) {
      AppLogger.e('ApiPrescriptionRepository.$callerName error', e, stackTrace);
      return [];
    }
  }
}

class _AuthenticatedSession {
  const _AuthenticatedSession({
    required this.staffId,
    required this.clinicId,
  });
  final String staffId;
  final String clinicId;
}
