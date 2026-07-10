// End-to-end happy path: launch -> OTP login -> home -> open records.
//
// Run headlessly (no device/emulator needed):
//   flutter test integration_test/app_test.dart
//
// Backend calls are stubbed via injected fakes (PatientApp's `repository` and
// `authRepository` constructor seams) rather than a live server, so this
// drives the *real* app widget tree end to end without any network access.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:patient_app/main.dart';
import 'package:patient_app/models/patient_auth_response.dart';
import 'package:patient_app/services/api_patient_auth_repository.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

/// Canned "existing phone" OTP flow — logs in directly on verify, exactly
/// like a real returning patient, without touching the network.
class _StubAuthRepository extends ApiPatientAuthRepository {
  @override
  Future<bool> requestOtp(String phone) async => true;

  @override
  Future<OtpVerifyResult> verifyOtp({
    required String phone,
    required String otp,
  }) async => const OtpVerifyResult(
    auth: PatientAuthResponse(
      patientId: 'e2e-patient-1',
      clinicId: 'clinic-1',
      accessToken: 'access-token',
      refreshToken: 'refresh-token',
    ),
  );
}

Finder byDecorationLabel(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets('launch -> OTP login -> home -> open records', (tester) async {
    await tester.pumpWidget(
      PatientApp(
        repository: MockPatientRepository(),
        authRepository: _StubAuthRepository(),
      ),
    );
    await tester.pumpAndSettle();

    // Launch: unauthenticated, so the OTP login screen is what boots up.
    expect(find.text('Patient Login'), findsOneWidget);

    // Login: request OTP, then verify it.
    await tester.enterText(byDecorationLabel('Phone Number'), '9876543210');
    await tester.tap(find.text('Request OTP'));
    await tester.pumpAndSettle();

    expect(find.text('Enter OTP'), findsOneWidget);

    await tester.enterText(byDecorationLabel('Enter OTP'), '123456');
    await tester.tap(find.text('Verify & Login'));
    await tester.pumpAndSettle();

    // Home: real navigation off the login screen onto the tabbed shell.
    expect(find.text('Patient Login'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Records'), findsOneWidget);

    // Open records: tap the bottom-nav Records tab.
    await tester.tap(find.text('Records'));
    await tester.pumpAndSettle();

    expect(find.text('Health Vault'), findsOneWidget);
    // Seeded by MockPatientRepository.getPatientRecords().
    expect(find.text('Blood Test'), findsOneWidget);
  });
}
