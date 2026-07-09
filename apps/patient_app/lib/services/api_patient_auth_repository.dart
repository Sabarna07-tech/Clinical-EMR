import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';
import '../core/logger.dart';
import '../models/patient_auth_response.dart';

/// Outcome of verifying an OTP: either the caller is logged in ([auth] set) or
/// the phone is verified but has no profile yet ([registrationRequired] with a
/// scoped [registrationToken] that authorizes completing registration).
class OtpVerifyResult {
  const OtpVerifyResult({
    this.auth,
    this.registrationRequired = false,
    this.registrationToken,
  });

  final PatientAuthResponse? auth;
  final bool registrationRequired;
  final String? registrationToken;
}

class ApiPatientAuthRepository {
  ApiPatientAuthRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _secureStorage = FlutterSecureStorage();
  static const _sessionKey = 'patient_auth_session_user';

  String get _baseUrl => ApiConfig.getBaseUrl();

  /// Requests an OTP. The backend responds identically whether or not the phone
  /// is registered (anti-enumeration), so this only reports send success/failure;
  /// registration status is discovered later, at [verifyOtp].
  Future<bool> requestOtp(String phone) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/patient/request-otp');

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone.trim()}),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: patient/request-otp failed - ${response.statusCode} ${response.body}',
        );
        return false;
      }

      AppLogger.i('API Success: patient/request-otp completed');
      return true;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/request-otp request failed',
        error,
        stackTrace,
      );
      return false;
    }
  }

  /// Completes registration for a phone that was verified at [verifyOtp], using
  /// the scoped [registrationToken] it returned. On success the patient is
  /// created and logged in (tokens returned), mirroring a normal verify.
  Future<PatientAuthResponse?> registerPatient({
    required String registrationToken,
    required String name,
    required String clinicId,
    String? dob,
    String? gender,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/patient/register');

    try {
      final body = {
        'name': name.trim(),
        'clinic_id': clinicId.trim(),
        'registration_token': registrationToken,
        if (dob != null && dob.isNotEmpty) 'dob': dob,
        if (gender != null && gender.isNotEmpty) 'gender': gender,
      };

      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: patient/register failed - ${response.statusCode} ${response.body}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        AppLogger.e('API Error: patient/register returned invalid JSON');
        return null;
      }

      final result = PatientAuthResponse.fromJson(decoded);
      if (result.patientId.isEmpty) {
        AppLogger.e('API Error: patient/register missing patient_id in response');
        return null;
      }

      await _persistSession(result);
      AppLogger.i('API Success: patient/register completed for patientId=${result.patientId}');
      return result;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/register request failed',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<OtpVerifyResult> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/patient/verify-otp');

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone.trim(), 'otp': otp.trim()}),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: patient/verify-otp failed - ${response.statusCode} ${response.body}',
        );
        return const OtpVerifyResult();
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        AppLogger.e('API Error: patient/verify-otp returned invalid JSON');
        return const OtpVerifyResult();
      }

      // Verified phone with no profile yet: registration is required and the
      // response carries a scoped token to complete it.
      if (decoded['registration_required'] == true) {
        AppLogger.i('API Success: patient/verify-otp — registration required');
        return OtpVerifyResult(
          registrationRequired: true,
          registrationToken: decoded['registration_token']?.toString(),
        );
      }

      final result = PatientAuthResponse.fromJson(decoded);
      if (result.patientId.isEmpty) {
        AppLogger.e('API Error: patient/verify-otp missing patient_id in response');
        return const OtpVerifyResult();
      }

      await _persistSession(result);
      AppLogger.i(
        'API Success: patient/verify-otp completed for patientId=${result.patientId}',
      );
      return OtpVerifyResult(auth: result);
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/verify-otp request failed',
        error,
        stackTrace,
      );
      return const OtpVerifyResult();
    }
  }

  /// Persists JWT tokens (secure storage) and the session context (prefs) after
  /// a successful login or registration.
  Future<void> _persistSession(PatientAuthResponse result) async {
    if (result.accessToken != null) {
      await _secureStorage.write(key: 'jwt_token', value: result.accessToken);
      if (result.refreshToken != null) {
        await _secureStorage.write(key: 'refresh_token', value: result.refreshToken);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(result.toJson()));
  }

  Future<void> logout() async {
    try {
      final token = await _secureStorage.read(key: 'jwt_token');
      if (token != null) {
        final uri = Uri.parse('$_baseUrl/v1/auth/logout');
        await _client.post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        );
      }
    } catch (e) {
      AppLogger.e('API Error during logout call to backend: $e');
    } finally {
      // Clear tokens and session regardless of backend success
      await _secureStorage.delete(key: 'jwt_token');
      await _secureStorage.delete(key: 'refresh_token');
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionKey);
      AppLogger.i('Patient successfully logged out from client.');
    }
  }
}
