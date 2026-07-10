// End-to-end happy path: launch -> login -> open a patient -> add a visit.
//
// Run against a connected device/emulator (no manual driving needed):
//   flutter test integration_test/app_test.dart -d <device-id>
// A desktop target (Windows/Linux/macOS) also works, provided that
// platform's native toolchain is fully installed (Windows needs the C++ ATL
// component for flutter_secure_storage's Windows plugin).
//
// The staff repository is stubbed via ClinicApp's `authProvider` constructor
// seam (no network access); the active doctor + one patient are seeded
// directly into the local sqlite cache so the rest of the flow (PIN setup,
// home, patient details, add visit, local persistence) drives the *real*
// app end to end. Offline mode is set so Save Visit writes straight to the
// local cache instead of attempting a live backend call.
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/staff.dart';
import 'package:clinic_emr/main.dart';
import 'package:clinic_emr/providers/auth_provider.dart';
import 'package:clinic_emr/services/api_staff_repository.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Canned staff OTP flow — verifies directly to a signed-in doctor, without
/// touching the network.
class _StubStaffRepository extends ApiStaffRepository {
  @override
  Future<bool> requestOtp({required String phone, String? clinicId}) async =>
      true;

  @override
  Future<ClinicStaff?> verifyOtp({
    required String phone,
    required String otp,
    String? clinicId,
  }) async => ClinicStaff(
    id: 'doc-e2e-1',
    clinicId: 'clinic-e2e-1',
    name: 'Dr. E2E Test',
    role: 'Doctor',
    phone: phone,
    email: 'doctor@e2e.local',
    permissions: const StaffPermissions(),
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
  const patientId = 'patient-e2e-1';

  setUp(() async {
    SharedPreferences.setMockInitialValues({'offline_mode': true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);

    // Seed an active doctor (PIN setup routes to HomeScreen only when one
    // exists — otherwise it goes to clinic onboarding) and one patient to
    // open in the flow.
    await DatabaseHelper.instance.saveDoctorProfile(
      Doctor(
        id: 'doc-e2e-1',
        clinicId: 'clinic-e2e-1',
        fullName: 'Dr. E2E Test',
        qualification: 'MBBS',
        specializationCode: 'general',
        specializationLabel: 'General Medicine',
        registrationNumber: 'REG-E2E-1',
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
        displayName: 'Dr. E2E Test',
      ),
    );
    await DatabaseHelper.instance.insertPatient(
      Patient(
        patientId: patientId,
        name: 'Ravi Kumar',
        age: 40,
        sex: 'Male',
        phone: '9999999999',
        address: 'Kolkata',
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets('launch -> login -> open a patient -> add a visit', (
    tester,
  ) async {
    final authProvider = AuthProvider(staffRepository: _StubStaffRepository());

    await tester.pumpWidget(
      ClinicApp(
        isPinSet: false,
        initialLanguage: 'en',
        initialThemeMode: ThemeMode.light,
        authProvider: authProvider,
      ),
    );
    await tester.pumpAndSettle();

    // Launch: unauthenticated -> welcome screen.
    expect(find.text('I am a Doctor'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue as Doctor'));
    await tester.tap(find.text('Continue as Doctor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Doctor Login'), findsOneWidget);

    // Login: request + verify OTP.
    await tester.enterText(byDecorationLabel('Phone Number'), '9999999999');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.enterText(byDecorationLabel('Enter OTP'), '123456');
    await tester.tap(find.text('Verify & Login'));
    await tester.pumpAndSettle();

    // First run -> PIN setup. Tap out a 4-digit PIN.
    expect(find.text('Set Your App PIN'), findsOneWidget);
    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // Home: the seeded patient is listed.
    expect(find.text('Ravi Kumar'), findsOneWidget);
    await tester.tap(find.text('Ravi Kumar'));
    await tester.pumpAndSettle();

    // Open a patient -> Add Visit.
    await tester.tap(find.text('Add Visit'));
    await tester.pumpAndSettle();

    expect(find.text('New Visit'), findsOneWidget);
    await tester.enterText(
      byDecorationLabel('Symptoms'),
      'Fever for two days',
    );
    await tester.tap(find.text('Save Visit'));
    await tester.pumpAndSettle();

    expect(find.text('Visit Saved'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Skip'));
    await tester.pumpAndSettle();

    // The visit actually persisted to the local cache.
    final visits = await DatabaseHelper.instance.getVisitsForPatient(
      patientId,
    );
    expect(visits.any((v) => v.symptoms == 'Fever for two days'), isTrue);
  });
}
