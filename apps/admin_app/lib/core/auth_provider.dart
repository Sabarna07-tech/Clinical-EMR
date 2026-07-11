import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

class AuthProvider extends ChangeNotifier {
  final _storage = const FlutterSecureStorage();
  bool _isAuthenticated = false;
  bool _isLoading = true;
  String? _staffName;
  String? _role;

  bool get isAuthenticated => _isAuthenticated;
  bool get isLoading => _isLoading;
  String? get staffName => _staffName;
  String? get role => _role;

  AuthProvider() {
    _checkAuth();
  }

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
      // Endpoint from doctor_app auth logic
      final response = await http.post(
        Uri.parse('${ApiConfig.getBaseUrl()}/v1/auth/staff/verify'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone, 'otp': otp}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Assuming backend returns token in 'access_token' or similar
        final token = data['access_token'] ?? data['token'];
        final staff = data['staff'] ?? {};
        
        if (token != null) {
          await _storage.write(key: 'jwt_token', value: token);
          await _storage.write(key: 'staff_name', value: staff['name'] ?? 'Admin');
          await _storage.write(key: 'role', value: staff['role'] ?? 'Admin');
          
          _isAuthenticated = true;
          _staffName = staff['name'];
          _role = staff['role'];
          notifyListeners();
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('Login error: $e');
      return false;
    }
  }

  Future<void> logout() async {
    await _storage.delete(key: 'jwt_token');
    await _storage.delete(key: 'staff_name');
    await _storage.delete(key: 'role');
    _isAuthenticated = false;
    _staffName = null;
    _role = null;
    notifyListeners();
  }
}
