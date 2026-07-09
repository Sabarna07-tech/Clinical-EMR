import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:patient_app/models/patient_auth_response.dart';
import 'package:patient_app/providers/patient_auth_provider.dart';
import 'package:patient_app/services/api_patient_auth_repository.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

/// Stub auth repository: returns canned OTP-flow results and records how it was
/// called, so we can assert onboarding routing without touching the network.
class _StubAuthRepository extends ApiPatientAuthRepository {
  bool requestOtpResult = true;
  OtpVerifyResult verifyResult = const OtpVerifyResult();
  PatientAuthResponse? registerResult;

  String? lastRegistrationToken;

  @override
  Future<bool> requestOtp(String phone) async => requestOtpResult;

  @override
  Future<OtpVerifyResult> verifyOtp({
    required String phone,
    required String otp,
  }) async => verifyResult;

  @override
  Future<PatientAuthResponse?> registerPatient({
    required String registrationToken,
    required String name,
    required String clinicId,
    String? dob,
    String? gender,
  }) async {
    lastRegistrationToken = registrationToken;
    return registerResult;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  PatientAuthProvider buildProvider(_StubAuthRepository auth) =>
      PatientAuthProvider(
        repository: MockPatientRepository(),
        authRepository: auth,
      );

  test('new phone: verify reveals registration, then register logs in', () async {
    final auth = _StubAuthRepository()
      ..verifyResult = const OtpVerifyResult(
        registrationRequired: true,
        registrationToken: 'reg-token-123',
      );
    final provider = buildProvider(auth);

    // request-otp always advances to the OTP step (no registration hint yet).
    expect(await provider.requestOtp('9990001111'), isTrue);
    expect(provider.isOtpRequested, isTrue);
    expect(provider.isRegistrationRequired, isFalse);

    // Verifying an unregistered phone reveals registration is required — a
    // success that routes to the registration form, not an error.
    expect(await provider.verifyOtp('123456'), isTrue);
    expect(provider.isRegistrationRequired, isTrue);
    expect(provider.isOtpRequested, isFalse);
    expect(provider.isAuthenticated, isFalse);

    // Completing the profile uses the scoped token and logs the patient in.
    auth.registerResult = const PatientAuthResponse(
      patientId: 'patient-1',
      clinicId: 'clinic-1',
      accessToken: 'access',
      refreshToken: 'refresh',
    );
    expect(
      await provider.registerPatient(name: 'New Patient', clinicId: 'clinic-1'),
      isTrue,
    );
    expect(auth.lastRegistrationToken, 'reg-token-123');
    expect(provider.isAuthenticated, isTrue);
    expect(provider.isRegistrationRequired, isFalse);
  });

  test('existing phone: verify logs in directly', () async {
    final auth = _StubAuthRepository()
      ..verifyResult = const OtpVerifyResult(
        auth: PatientAuthResponse(
          patientId: 'patient-2',
          clinicId: 'clinic-2',
          accessToken: 'access',
          refreshToken: 'refresh',
        ),
      );
    final provider = buildProvider(auth);

    expect(await provider.requestOtp('9992223333'), isTrue);
    expect(provider.isOtpRequested, isTrue);

    expect(await provider.verifyOtp('123456'), isTrue);
    expect(provider.isAuthenticated, isTrue);
    expect(provider.isRegistrationRequired, isFalse);
    expect(provider.currentPatientId, 'patient-2');
  });

  test('register is refused without a verified-phone token', () async {
    final auth = _StubAuthRepository();
    final provider = buildProvider(auth);

    // No verify happened → no registration token → the API is never called.
    expect(
      await provider.registerPatient(name: 'X', clinicId: 'clinic-1'),
      isFalse,
    );
    expect(auth.lastRegistrationToken, isNull);
    expect(provider.isAuthenticated, isFalse);
  });
}
