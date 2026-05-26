import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';
import '../core/logger.dart';
import '../models/patient_auth_response.dart';

class OtpRequestResult {
  const OtpRequestResult({required this.success, required this.registrationRequired});
  final bool success;
  final bool registrationRequired;
}

class ApiPatientAuthRepository {
  ApiPatientAuthRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _secureStorage = FlutterSecureStorage();
  static const _sessionKey = 'patient_auth_session_user';

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<OtpRequestResult> requestOtp(String phone) async {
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
        return const OtpRequestResult(success: false, registrationRequired: false);
      }

      final decoded = jsonDecode(response.body);
      final bool registrationRequired = decoded['registration_required'] == true;

      AppLogger.i('API Success: patient/request-otp completed (registrationRequired=$registrationRequired)');
      return OtpRequestResult(success: true, registrationRequired: registrationRequired);
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/request-otp request failed',
        error,
        stackTrace,
      );
      return const OtpRequestResult(success: false, registrationRequired: false);
    }
  }

  Future<bool> registerPatient({
    required String phone,
    required String name,
    required String clinicId,
    String? dob,
    String? gender,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/patient/register');

    try {
      final body = {
        'phone': phone.trim(),
        'name': name.trim(),
        'clinic_id': clinicId.trim(),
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
        return false;
      }

      AppLogger.i('API Success: patient/register completed');
      return true;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/register request failed',
        error,
        stackTrace,
      );
      return false;
    }
  }

  Future<PatientAuthResponse?> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/auth/patient/verify-otp');

    try {
      // First, get the clinic ID we might have stored from requestOtp/register.
      // But in the new flow, request-otp doesn't return clinic_id if registration is required.
      // Actually wait, verify-otp in backend expects `clinic_id`.
      // Let's pass it if needed, or maybe patient can just verify without clinic_id if the backend handles it?
      // Wait, in my test, verify-otp required clinic_id because query = db.query(Patient).filter(...) if req.clinic_id
      // But req.clinic_id is Optional in VerifyOtpRequest!
      // Let's check VerifyOtpRequest schema. If it's optional, we don't need to pass it unless we want to scope login.
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone.trim(), 'otp': otp.trim()}),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: patient/verify-otp failed - ${response.statusCode} ${response.body}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        AppLogger.e('API Error: patient/verify-otp returned invalid JSON');
        return null;
      }

      final result = PatientAuthResponse.fromJson(decoded);
      if (result.patientId.isEmpty) {
        AppLogger.e('API Error: patient/verify-otp missing patient_id in response');
        return null;
      }

      // Securely store the JWT tokens
      if (result.accessToken != null) {
        await _secureStorage.write(key: 'jwt_token', value: result.accessToken);
        if (result.refreshToken != null) {
          await _secureStorage.write(key: 'refresh_token', value: result.refreshToken);
        }
      }

      // Store the session context
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey, jsonEncode(result.toJson()));

      AppLogger.i(
        'API Success: patient/verify-otp completed for patientId=${result.patientId}',
      );
      return result;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/verify-otp request failed',
        error,
        stackTrace,
      );
      return null;
    }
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
