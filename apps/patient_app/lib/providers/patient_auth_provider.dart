import 'dart:async';

import 'package:clinic_domain/models/patient.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/logger.dart';
import '../models/patient_auth_response.dart';
import '../services/api_patient_auth_repository.dart';
import '../services/mock_patient_repository.dart';

class PatientAuthProvider extends ChangeNotifier {
  PatientAuthProvider({
    required MockPatientRepository repository,
    ApiPatientAuthRepository? authRepository,
    Patient? initialUser,
    String? initialPatientId,
  }) : _repository = repository,
       _authRepository = authRepository ?? ApiPatientAuthRepository(),
       _currentUser = initialUser,
       _currentPatientId = initialPatientId ?? initialUser?.patientId {
    if (initialUser == null && (initialPatientId == null || initialPatientId.isEmpty)) {
      unawaited(restoreSessionIfAvailable());
    } else {
      _isHydrated = true;
    }
  }

  static const String _sessionPatientIdKey = 'patient_auth_patient_id';

  final MockPatientRepository _repository;
  final ApiPatientAuthRepository _authRepository;

  Patient? _currentUser;
  String? _currentPatientId;
  String? _primaryPatientId;
  bool _isLoading = false;
  bool _isHydrated = false;
  String? _errorMessage;
  bool _otpRequested = false;
  bool _registrationRequired = false;
  String? _pendingPhone;
  // Scoped token from a successful verify of an unregistered phone; authorizes
  // completing registration for that phone (see registerPatient).
  String? _registrationToken;

  Patient? get currentUser => _currentUser;
  String? get currentPatientId => _currentPatientId;
  String? get primaryPatientId => _primaryPatientId;
  bool get isViewingProxyProfile =>
      _primaryPatientId != null &&
      _currentPatientId != null &&
      _primaryPatientId != _currentPatientId;
  bool get isLoading => _isLoading;
  bool get isHydrated => _isHydrated;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => (_currentPatientId ?? '').isNotEmpty;
  bool get isOtpRequested => _otpRequested;
  bool get isRegistrationRequired => _registrationRequired;
  String? get pendingPhone => _pendingPhone;

  Future<bool> requestOtp(String phone) async {
    final normalizedPhone = phone.trim();
    if (normalizedPhone.isEmpty) {
      _errorMessage = 'Please enter your phone number.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Anti-enumeration: request-otp gives no registration hint. Everyone goes
      // to the OTP step; whether registration is needed is learned at verify.
      final ok = await _authRepository.requestOtp(normalizedPhone);
      if (!ok) {
        _errorMessage = 'Unable to send OTP. Please try again.';
        AppLogger.e('API Error: patient request OTP failed for $normalizedPhone');
        return false;
      }

      _pendingPhone = normalizedPhone;
      _registrationRequired = false;
      _registrationToken = null;
      _otpRequested = true;
      AppLogger.i('API Success: patient OTP requested for $normalizedPhone');
      return true;
    } catch (error, stackTrace) {
      _errorMessage = 'Unable to send OTP. Please try again.';
      AppLogger.e(
        'API Error: patient request OTP exception',
        error,
        stackTrace,
      );
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> registerPatient({
    required String name,
    required String clinicId,
    String? dob,
    String? gender,
  }) async {
    final token = _registrationToken;
    if (token == null || token.isEmpty) {
      _errorMessage = 'Please verify your phone number first.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // The verified phone is carried by the scoped registration token, so no
      // phone is passed here. Success creates the profile AND logs the patient in.
      final authResult = await _authRepository.registerPatient(
        registrationToken: token,
        name: name,
        clinicId: clinicId,
        dob: dob,
        gender: gender,
      );

      if (authResult == null) {
        _errorMessage = 'Registration failed. Please check the invite code and try again.';
        return false;
      }

      await _applyAuthenticatedSession(authResult);
      AppLogger.i('API Success: patient registered and logged in');
      return true;
    } catch (error, stackTrace) {
      _errorMessage = 'Registration failed due to an error.';
      AppLogger.e('API Error: patient registration exception', error, stackTrace);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> verifyOtp(String otp) async {
    final pendingPhone = _pendingPhone;
    if (pendingPhone == null || pendingPhone.isEmpty) {
      _errorMessage = 'Please enter phone number first.';
      notifyListeners();
      return false;
    }

    final normalizedOtp = otp.trim();
    if (normalizedOtp.isEmpty) {
      _errorMessage = 'Please enter OTP.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _authRepository.verifyOtp(
        phone: pendingPhone,
        otp: normalizedOtp,
      );

      // Verified phone with no profile yet → move to the registration step using
      // the scoped token. This is a success, not an error.
      if (result.registrationRequired) {
        _registrationToken = result.registrationToken;
        _registrationRequired = true;
        _otpRequested = false;
        AppLogger.i('API Success: patient verify OTP — registration required');
        return true;
      }

      final authResult = result.auth;
      if (authResult == null) {
        _errorMessage = 'Invalid OTP. Please try again.';
        AppLogger.e('API Error: patient verify OTP failed for $pendingPhone');
        return false;
      }

      await _applyAuthenticatedSession(authResult);
      AppLogger.i(
        'API Success: patient verify OTP completed for ${authResult.patientId}',
      );
      return true;
    } catch (error, stackTrace) {
      _errorMessage = 'Login failed. Please try again.';
      AppLogger.e('API Error: patient verify OTP exception', error, stackTrace);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Applies a successful login/registration result: sets the active profile,
  /// persists tokens + session, and clears the transient OTP-flow state.
  Future<void> _applyAuthenticatedSession(PatientAuthResponse authResult) async {
    _currentPatientId = authResult.patientId;
    _primaryPatientId = authResult.patientId;
    _currentUser = authResult.patient;
    _otpRequested = false;
    _registrationRequired = false;
    _registrationToken = null;
    _pendingPhone = null;

    await _persistPatientId(authResult.patientId);
    if (authResult.accessToken != null) {
      const storage = FlutterSecureStorage();
      await storage.write(key: 'jwt_token', value: authResult.accessToken);
    }
    if (authResult.refreshToken != null) {
      const storage = FlutterSecureStorage();
      await storage.write(key: 'refresh_token', value: authResult.refreshToken);
    }

    _repository.updateSessionContext(
      clinicId: authResult.clinicId,
      patientId: authResult.patientId,
    );

    if (_currentUser == null) {
      try {
        _currentUser = await _repository.getPatientProfile(authResult.patientId);
      } catch (_) {}
    }
  }

  Future<bool> login(String phone) => requestOtp(phone);

  /// Switches the active profile to a linked family/proxy member
  /// (or back to the primary account). The dashboard reloads because
  /// the root widget watches [currentPatientId].
  Future<void> switchActiveProfile(String patientId) async {
    final normalizedId = patientId.trim();
    if (normalizedId.isEmpty || normalizedId == _currentPatientId) {
      return;
    }

    _currentPatientId = normalizedId;
    _repository.updateSessionContext(patientId: normalizedId);

    try {
      _currentUser = await _repository.getPatientProfile(normalizedId);
    } catch (_) {}

    AppLogger.i('AuthProvider: switched active profile to $normalizedId');
    notifyListeners();
  }

  Future<void> switchBackToPrimaryProfile() async {
    final primaryId = _primaryPatientId;
    if (primaryId != null && primaryId.isNotEmpty) {
      await switchActiveProfile(primaryId);
    }
  }

  void resetOtpFlow() {
    _otpRequested = false;
    _registrationRequired = false;
    _registrationToken = null;
    _pendingPhone = null;
    _errorMessage = null;
    notifyListeners();
  }

  /// Called by [AuthHttpClient] when a token refresh fails: the refresh token is
  /// gone or rejected, so the session can't be recovered. Tokens are already
  /// cleared by the client; drop the in-memory session so the app routes to
  /// login instead of rendering broken/empty screens.
  void handleSessionExpired() {
    if (!isAuthenticated && !_otpRequested && !_registrationRequired) {
      return; // already signed out — nothing to tear down
    }
    AppLogger.i('Session expired: refresh failed, signing out.');
    logout();
  }

  void logout() {
    unawaited(_clearPersistedPatientId());
    const storage = FlutterSecureStorage();
    unawaited(storage.delete(key: 'jwt_token'));
    unawaited(storage.delete(key: 'refresh_token'));
    _repository.updateSessionContext(
      clinicId: '00000000-0000-0000-0000-000000000000',
      patientId: '00000000-0000-0000-0000-000000000000',
    );
    _currentUser = null;
    _currentPatientId = null;
    _primaryPatientId = null;
    _otpRequested = false;
    _registrationRequired = false;
    _registrationToken = null;
    _pendingPhone = null;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> restoreSessionIfAvailable() async {
    if ((_currentPatientId ?? '').isNotEmpty) {
      _isHydrated = true;
      notifyListeners();
      return;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final persistedPatientId = prefs.getString(_sessionPatientIdKey);

      if (persistedPatientId != null && persistedPatientId.trim().isNotEmpty) {
        _currentPatientId = persistedPatientId.trim();
        _primaryPatientId = _currentPatientId;
        _repository.updateSessionContext(patientId: _currentPatientId);

        try {
          _currentUser = await _repository.getPatientProfile(
            _currentPatientId!,
          );
        } catch (_) {}
      }
    } catch (error, stackTrace) {
      AppLogger.e(
        'AuthProvider: restoreSessionIfAvailable failed',
        error,
        stackTrace,
      );
    } finally {
      _isHydrated = true;
      notifyListeners();
    }
  }

  Future<void> _persistPatientId(String patientId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionPatientIdKey, patientId);
  }

  Future<void> _clearPersistedPatientId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionPatientIdKey);
  }
}
