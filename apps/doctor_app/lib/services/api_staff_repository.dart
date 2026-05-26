import 'dart:convert';

import 'package:clinic_domain/models/staff.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api_config.dart';
import '../core/logger.dart';

class ApiStaffRepository {
  ApiStaffRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String _sessionUserKey = 'doctor_auth_session_user';

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<List<ClinicStaff>> getClinicStaff(String clinicId) async {
    final session = await _requireSession();
    final uri = Uri.parse(
      '$_baseUrl/v1/staff',
    ).replace(queryParameters: {'clinic_id': clinicId});

    try {
      final response = await _client.get(
        uri,
        headers: _buildHeaders(session, clinicId: clinicId),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = _extractErrorMessage(
          response.body,
          fallback: 'Unable to load clinic staff.',
        );
        AppLogger.e(
          'API Error: getClinicStaff failed - ${response.statusCode} ${response.body}',
        );
        throw Exception(message);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        throw Exception('Staff service returned an invalid response.');
      }

      final staff = <ClinicStaff>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        staff.add(ClinicStaff.fromMap(Map<String, dynamic>.from(item)));
      }
      AppLogger.i(
        'API Success: getClinicStaff returned ${staff.length} records',
      );
      return staff;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: getClinicStaff request failed',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<ClinicStaff> addStaffMember({
    required String clinicId,
    required String name,
    required String phone,
    required String role,
    required Map<String, dynamic> permissions,
  }) async {
    final session = await _requireSession();
    final uri = Uri.parse('$_baseUrl/v1/staff');

    try {
      final response = await _client.post(
        uri,
        headers: _buildHeaders(
          session,
          clinicId: clinicId,
          includeJsonContentType: true,
        ),
        body: jsonEncode({
          'name': name.trim(),
          'phone': phone.trim(),
          'role': role,
          'permissions': permissions,
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = _extractErrorMessage(
          response.body,
          fallback: 'Unable to add staff member.',
        );
        AppLogger.e(
          'API Error: addStaffMember failed - ${response.statusCode} ${response.body}',
        );
        throw Exception(message);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw Exception('Staff service returned an invalid response.');
      }

      AppLogger.i('API Success: addStaffMember completed');
      return ClinicStaff.fromMap(decoded);
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: addStaffMember request failed',
        error,
        stackTrace,
      );
      rethrow;
    }
  }

  Future<List<ClinicStaff>> listStaff({String? clinicId}) async {
    try {
      if (clinicId == null || clinicId.trim().isEmpty) {
        return const <ClinicStaff>[];
      }
      return await getClinicStaff(clinicId);
    } catch (error, stackTrace) {
      AppLogger.e('API Error: listStaff request failed', error, stackTrace);
      return const <ClinicStaff>[];
    }
  }

  Future<ClinicStaff?> createStaff(ClinicStaff input) async {
    try {
      return await addStaffMember(
        clinicId: input.clinicId,
        name: input.name,
        phone: input.phone,
        role: input.role,
        permissions: _permissionsPayloadFromStaffPermissions(input.permissions),
      );
    } catch (error, stackTrace) {
      AppLogger.e('API Error: createStaff request failed', error, stackTrace);
      return null;
    }
  }

  Future<ClinicStaff?> updateStaff(ClinicStaff input) async {
    final id = input.id;
    if (id == null) return null;

    final session = await _requireSession();
    final resolvedClinicId = input.clinicId.isNotEmpty
        ? input.clinicId
        : session.clinicId;
    final uri = Uri.parse(
      '$_baseUrl/v1/staff/$id',
    ).replace(queryParameters: {'clinic_id': resolvedClinicId});
    try {
      final response = await _client.put(
        uri,
        headers: _buildHeaders(
          session,
          clinicId: resolvedClinicId,
          includeJsonContentType: true,
        ),
        body: jsonEncode(_toApiPayload(input, clinicId: resolvedClinicId)),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: updateStaff failed - ${response.statusCode} ${response.body}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      AppLogger.i('API Success: updateStaff completed');
      return ClinicStaff.fromMap(decoded);
    } catch (error, stackTrace) {
      AppLogger.e('API Error: updateStaff request failed', error, stackTrace);
      return null;
    }
  }

  Future<bool> deleteStaff(String id, {String? clinicId}) async {
    final session = await _requireSession();
    final resolvedClinicId = clinicId != null && clinicId.isNotEmpty
        ? clinicId
        : session.clinicId;
    final uri = Uri.parse(
      '$_baseUrl/v1/staff/$id',
    ).replace(queryParameters: {'clinic_id': resolvedClinicId});
    try {
      final response = await _client.delete(
        uri,
        headers: _buildHeaders(session, clinicId: resolvedClinicId),
      );
      final isSuccess =
          response.statusCode == 204 ||
          (response.statusCode >= 200 && response.statusCode < 300);
      if (isSuccess) {
        AppLogger.i('API Success: deleteStaff completed');
      } else {
        AppLogger.e(
          'API Error: deleteStaff failed - ${response.statusCode} ${response.body}',
        );
      }
      return isSuccess;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: deleteStaff request failed', error, stackTrace);
      return false;
    }
  }

  Future<bool> requestOtp({required String phone, String? clinicId}) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/request-otp');
    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'phone': phone.trim(),
          if (clinicId != null && clinicId.isNotEmpty) 'clinic_id': clinicId,
        }),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: requestOtp failed - ${response.statusCode} ${response.body}',
        );

        String message = 'Unable to send OTP. Please try again.';
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map && decoded['detail'] != null) {
            message = decoded['detail'].toString();
          }
        } catch (_) {}

        throw Exception(message);
      }
      AppLogger.i('API Success: requestOtp completed');
      return true;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: requestOtp request failed', error, stackTrace);
      rethrow;
    }
  }

  Future<ClinicStaff?> verifyOtp({
    required String phone,
    required String otp,
    String? clinicId,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/verify-otp');
    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'phone': phone.trim(),
          'otp': otp.trim(),
          if (clinicId != null && clinicId.isNotEmpty) 'clinic_id': clinicId,
        }),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: verifyOtp failed - ${response.statusCode} ${response.body}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        AppLogger.e('API Error: verifyOtp received invalid server response');
        return null;
      }

      AppLogger.i('API Success: verifyOtp completed');
      return ClinicStaff.fromMap(decoded);
    } catch (error, stackTrace) {
      AppLogger.e('API Error: verifyOtp request failed', error, stackTrace);
      return null;
    }
  }

  Map<String, dynamic> _toApiPayload(
    ClinicStaff staff, {
    required String clinicId,
  }) {
    return {
      'name': staff.name,
      'role': staff.role,
      'phone': staff.phone,
      'is_active': true,
      'permissions': _permissionsPayloadFromStaffPermissions(staff.permissions),
    };
  }

  Map<String, dynamic> _permissionsPayloadFromStaffPermissions(
    StaffPermissions permissions,
  ) {
    return {
      'can_add_patient': permissions.canAddPatient,
      'can_manage_appointments': permissions.canManageAppointments,
      'can_view_billing': permissions.canManageBilling,
      'can_add_vitals': permissions.canRecordVitals,
      'can_manage_lab_tests': permissions.canManageLabTests,
      'can_manage_branch_admin': permissions.canManageBranchAdmin,
    };
  }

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

    const secureStorage = FlutterSecureStorage();
    final token = await secureStorage.read(key: 'jwt_token');
    return _AuthenticatedSession(staffId: staff.id!, clinicId: staff.clinicId, token: token);
  }

  Map<String, String> _buildHeaders(
    _AuthenticatedSession session, {
    String? clinicId,
    bool includeJsonContentType = false,
  }) {
    return {
      if (includeJsonContentType) 'Content-Type': 'application/json',
      if (session.token != null) 'Authorization': 'Bearer ${session.token}',
      'X-Staff-Id': session.staffId,
      'X-Clinic-Id': clinicId ?? session.clinicId,
    };
  }

  String _extractErrorMessage(String body, {required String fallback}) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {}
    return fallback;
  }
}

class _AuthenticatedSession {
  const _AuthenticatedSession({required this.staffId, required this.clinicId, this.token});

  final String staffId;
  final String clinicId;
  final String? token;
}
