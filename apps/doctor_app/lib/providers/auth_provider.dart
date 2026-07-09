import 'dart:async';
import 'dart:convert';

import 'package:clinic_domain/models/staff.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/logger.dart';
import '../services/api_auth_repository.dart';
import '../services/api_staff_repository.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({
    ApiStaffRepository? staffRepository,
    ApiAuthRepository? authRepository,
    ClinicStaff? initialUser,
  }) : _staffRepository = staffRepository ?? ApiStaffRepository(),
       _authRepository = authRepository ?? ApiAuthRepository(),
       _currentUser = initialUser {
    if (initialUser == null) {
      unawaited(restoreSessionIfAvailable());
    } else {
      _isHydrated = true;
      _isOnboarded = true;
    }
  }

  static const _secureStorage = FlutterSecureStorage();
  static const String _jwtKey = 'jwt_token';
  static const String _sessionUserKey = 'doctor_auth_session_user';
  static const String _onboardedKey = 'is_onboarded';

  final ApiStaffRepository _staffRepository;
  final ApiAuthRepository _authRepository;

  ClinicStaff? _currentUser;
  bool _isLoading = false;
  bool _isHydrated = false;
  bool _isOnboarded = false;
  String? _error;
  bool _otpRequested = false;
  String? _pendingPhone;

  ClinicStaff? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isLoading => _isLoading;
  bool get isHydrated => _isHydrated;
  bool get isOnboarded => _isOnboarded;
  String? get error => _error;
  bool get isOtpRequested => _otpRequested;
  String? get pendingPhone => _pendingPhone;

  Future<bool> registerDoctor(Map<String, dynamic> payload) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final staff = await _authRepository.registerDoctor(payload);
      _currentUser = staff;
      _isOnboarded = true;
      _otpRequested = false;
      _pendingPhone = null;
      await _persistCurrentUser(staff);
      await _persistOnboarded(true);

      AppLogger.i(
        'AuthProvider: registerDoctor session persisted for clinicId=${staff.clinicId}',
      );
      return true;
    } catch (error, stackTrace) {
      _error = _extractErrorMessage(error);
      AppLogger.e('AuthProvider: registerDoctor failed', error, stackTrace);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> requestOtp(String phoneNumber) async {
    final trimmed = phoneNumber.trim();
    if (trimmed.isEmpty) {
      _error = 'Phone number is required.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final success = await _staffRepository.requestOtp(phone: trimmed);
      if (!success) {
        _error = 'Unable to send OTP. Please check phone number and try again.';
        AppLogger.e('API Error: requestOtp failed for $trimmed');
        return false;
      }

      _otpRequested = true;
      _pendingPhone = trimmed;
      AppLogger.i('API Success: OTP requested for $trimmed');
      return true;
    } catch (error, stackTrace) {
      _error = _extractErrorMessage(error);
      AppLogger.e('API Error: requestOtp exception', error, stackTrace);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> verifyOtp(String otp) async {
    final trimmedOtp = otp.trim();
    final phone = _pendingPhone;

    if (phone == null || phone.isEmpty) {
      _error = 'Phone number is required.';
      notifyListeners();
      return false;
    }
    if (trimmedOtp.isEmpty) {
      _error = 'OTP is required.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final staff = await _staffRepository.verifyOtp(
        phone: phone,
        otp: trimmedOtp,
      );
      if (staff == null) {
        _error = 'Invalid OTP or staff member not found.';
        AppLogger.e('API Error: verifyOtp failed for $phone');
        return false;
      }

      _currentUser = staff;
      _isOnboarded = true;
      _otpRequested = false;
      _pendingPhone = null;
      await _persistCurrentUser(staff);
      await _persistOnboarded(true);
      AppLogger.i('API Success: verifyOtp completed for ${staff.phone}');
      return true;
    } catch (error, stackTrace) {
      _error = 'Unable to connect to server.';
      AppLogger.e('API Error: verifyOtp exception', error, stackTrace);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> login(String phoneNumber) => requestOtp(phoneNumber);

  void resetOtpFlow() {
    _otpRequested = false;
    _pendingPhone = null;
    _error = null;
    notifyListeners();
  }

  /// Called by AuthHttpClient when a token refresh fails: the refresh token is
  /// gone or rejected, so the session can't be recovered. Tokens are already
  /// cleared by the client; drop the in-memory session so the app routes back to
  /// login instead of rendering broken/empty screens.
  void handleSessionExpired() {
    if (!isAuthenticated && !_otpRequested) {
      return; // already signed out — nothing to tear down
    }
    AppLogger.i('Session expired: refresh failed, signing out.');
    logout();
  }

  void logout() {
    _currentUser = null;
    _isOnboarded = false;
    _otpRequested = false;
    _pendingPhone = null;
    _error = null;
    unawaited(_clearPersistedUser());
    unawaited(_persistOnboarded(false));
    notifyListeners();
  }

  void setAuthenticatedUser(ClinicStaff user) {
    _currentUser = user;
    _isOnboarded = true;
    _error = null;
    unawaited(_persistCurrentUser(user));
    unawaited(_persistOnboarded(true));
    notifyListeners();
  }

  String _extractErrorMessage(Object error) {
    final raw = error.toString();
    const prefix = 'Exception: ';
    if (raw.startsWith(prefix)) {
      return raw.substring(prefix.length).trim();
    }
    return raw.trim().isEmpty ? 'Unable to connect to server.' : raw.trim();
  }

  Future<void> restoreSessionIfAvailable() async {
    if (_currentUser != null) {
      _isHydrated = true;
      _isOnboarded = true;
      notifyListeners();
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _isOnboarded = prefs.getBool(_onboardedKey) ?? false;
      final encoded = prefs.getString(_sessionUserKey);
      if (encoded == null || encoded.trim().isEmpty) {
        _isHydrated = true;
        notifyListeners();
        return;
      }

      final decoded = jsonDecode(encoded);
      if (decoded is! Map<String, dynamic>) {
        _isHydrated = true;
        notifyListeners();
        return;
      }

      final staff = ClinicStaff.fromMap(decoded);
      if (staff.id == null || staff.id!.trim().isEmpty) {
        _isHydrated = true;
        notifyListeners();
        return;
      }
      if (staff.clinicId.trim().isEmpty ||
          staff.clinicId == '00000000-0000-0000-0000-000000000000') {
        _isHydrated = true;
        notifyListeners();
        return;
      }

      _currentUser = staff;
      _isOnboarded = true;
      _error = null;
      _isHydrated = true;
      AppLogger.i(
        'AuthProvider: restored session for phone=${staff.phone}, clinicId=${staff.clinicId}',
      );
      notifyListeners();
    } catch (error, stackTrace) {
      AppLogger.e(
        'AuthProvider: restoreSessionIfAvailable failed',
        error,
        stackTrace,
      );
      _isHydrated = true;
      notifyListeners();
    }
  }

  Future<void> _persistCurrentUser(ClinicStaff staff) async {
    final prefs = await SharedPreferences.getInstance();
    if (staff.accessToken != null) {
      await _secureStorage.write(key: _jwtKey, value: staff.accessToken);
    }
    await prefs.setString(_sessionUserKey, jsonEncode(staff.toMap()));
  }

  Future<void> _clearPersistedUser() async {
    final prefs = await SharedPreferences.getInstance();
    await _secureStorage.delete(key: _jwtKey);
    await prefs.remove(_sessionUserKey);
  }

  Future<void> _persistOnboarded(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardedKey, value);
  }
}
