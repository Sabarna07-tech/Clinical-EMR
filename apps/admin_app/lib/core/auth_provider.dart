import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'api_config.dart';
import 'logger.dart';

class AuthProvider extends ChangeNotifier {
  /// Authorization + silent refresh/retry come from the shared [AuthHttpClient].
  AuthProvider({http.Client? client}) : _client = client ?? sharedAuthHttpClient {
    _checkAuth();
  }

  final http.Client _client;
  final _storage = const FlutterSecureStorage();
  bool _isAuthenticated = false;
  bool _isLoading = true;
  String? _staffName;
  String? _role;

  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  String? get staffName => _staffName;
  String? get role => _role;

  Future<void> _checkAuth() async {
    final token = await _storage.read(key: 'jwt_token');
    if (token != null) {
      // Decode JWT slightly to get info if needed, or call /v1/auth/me
      // For now, assume authenticated
      _isAuthenticated = true;
      _staffName = await _storage.read(key: 'staff_name') ?? 'Admin';
      _role = await _storage.read(key: 'role') ?? 'Admin';
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> login(String phone, String otp) async {
    try {
      final baseUrl = ApiConfig.getBaseUrl();

      // The login screen collects phone + OTP in one form (no separate
      // "request OTP" step), so request the challenge transparently right
      // before verifying. Mirrors doctor_app/patient_app's two-step OTP flow
      // without changing this screen's one-step UI. The generic response is
      // intentionally ignored — a still-valid, already-requested OTP is
      // simply reissued.
      await _client.post(
        Uri.parse('$baseUrl/v1/auth/request-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone}),
      );

      final response = await _client.post(
        Uri.parse('$baseUrl/v1/auth/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone, 'otp': otp}),
      );

      if (response.statusCode != 200) {
        AppLogger.e(
          'Login failed: verify-otp returned ${response.statusCode}',
        );
        return false;
      }

      final data = jsonDecode(response.body);
      final accessToken = data['access_token']?.toString();
      if (accessToken == null || accessToken.isEmpty) {
        AppLogger.e('Login failed: verify-otp response had no access_token');
        return false;
      }
      final refreshToken = data['refresh_token']?.toString();
      final staffName = (data['name'] ?? 'Admin').toString();
      final staffRole = (data['role'] ?? 'Admin').toString();

      await _storage.write(key: 'jwt_token', value: accessToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _storage.write(key: 'refresh_token', value: refreshToken);
      }
      await _storage.write(key: 'staff_name', value: staffName);
      await _storage.write(key: 'role', value: staffRole);

      _isAuthenticated = true;
      _staffName = staffName;
      _role = staffRole;
      notifyListeners();
      return true;
    } catch (error, stackTrace) {
      AppLogger.e('Login error', error, stackTrace);
      return false;
    }
  }

  /// Called by [AuthHttpClient] when a token refresh fails: the refresh token
  /// is gone or rejected, so the session can't be recovered. Tokens are
  /// already cleared by the client; drop the in-memory session so the
  /// router's redirect (refreshListenable: this) routes back to /login
  /// instead of rendering broken screens.
  void handleSessionExpired() {
    if (!_isAuthenticated) {
      return; // already signed out — nothing to tear down
    }
    AppLogger.i('Session expired: refresh failed, signing out.');
    logout();
  }

  Future<void> logout() async {
    await _storage.delete(key: 'jwt_token');
    await _storage.delete(key: 'refresh_token');
    await _storage.delete(key: 'staff_name');
    await _storage.delete(key: 'role');
    _isAuthenticated = false;
    _staffName = null;
    _role = null;
    notifyListeners();
  }
}
