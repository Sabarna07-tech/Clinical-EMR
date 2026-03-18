import 'package:clinic_domain/models/patient.dart';
import 'package:flutter/foundation.dart';

import '../core/logger.dart';
import '../services/mock_patient_repository.dart';

class PatientAuthProvider extends ChangeNotifier {
  PatientAuthProvider({
    required MockPatientRepository repository,
    Patient? initialUser,
  }) : _repository = repository,
       _currentUser = initialUser;

  final MockPatientRepository _repository;

  Patient? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  bool _otpRequested = false;
  String? _pendingPhone;

  Patient? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _currentUser != null;
  bool get isOtpRequested => _otpRequested;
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
      final sent = await _repository.requestOtp(normalizedPhone);
      if (!sent) {
        _errorMessage = 'Unable to send OTP. Please try again.';
        AppLogger.e(
          'API Error: patient request OTP failed for $normalizedPhone',
        );
        return false;
      }

      _otpRequested = true;
      _pendingPhone = normalizedPhone;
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
      final patient = await _repository.verifyOtp(
        phone: pendingPhone,
        otp: normalizedOtp,
      );
      if (patient == null) {
        _errorMessage = 'Invalid OTP or patient not found.';
        AppLogger.e('API Error: patient verify OTP failed for $pendingPhone');
        return false;
      }

      _currentUser = patient;
      _otpRequested = false;
      _pendingPhone = null;
      _repository.updateSessionContext(
        clinicId: _repository.activeClinicId,
        patientId: patient.patientId,
      );
      AppLogger.i(
        'API Success: patient verify OTP completed for ${patient.patientId}',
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

  Future<bool> login(String phone) => requestOtp(phone);

  void resetOtpFlow() {
    _otpRequested = false;
    _pendingPhone = null;
    _errorMessage = null;
    notifyListeners();
  }

  void logout() {
    _repository.updateSessionContext(
      clinicId: '00000000-0000-0000-0000-000000000000',
      patientId: '00000000-0000-0000-0000-000000000000',
    );
    _currentUser = null;
    _otpRequested = false;
    _pendingPhone = null;
    _errorMessage = null;
    notifyListeners();
  }
}
