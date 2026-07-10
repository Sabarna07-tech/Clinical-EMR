import 'dart:async';

import 'package:clinic_ui_widgets/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:patient_app/models/patient_auth_response.dart';
import 'package:patient_app/providers/patient_auth_provider.dart';
import 'package:patient_app/screens/patient_login_screen.dart';
import 'package:patient_app/services/api_patient_auth_repository.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

/// Stub auth repository: returns canned OTP-flow results and records how it
/// was called, so we can drive login/registration routing without touching
/// the network.
class _StubAuthRepository extends ApiPatientAuthRepository {
  bool requestOtpResult = true;
  OtpVerifyResult verifyResult = const OtpVerifyResult();
  Completer<bool>? requestOtpGate;

  @override
  Future<bool> requestOtp(String phone) {
    if (requestOtpGate != null) return requestOtpGate!.future;
    return Future.value(requestOtpResult);
  }

  @override
  Future<OtpVerifyResult> verifyOtp({
    required String phone,
    required String otp,
  }) async => verifyResult;
}

Finder _byDecorationLabel(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

/// Mimics the app root's routing: shows the login screen while unauthenticated
/// and a marker "home" screen once PatientAuthProvider reports a session —
/// real navigation, not just a callback assertion.
Widget _buildHarness(PatientAuthProvider authProvider) {
  return ChangeNotifierProvider<PatientAuthProvider>.value(
    value: authProvider,
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: Consumer<PatientAuthProvider>(
        builder: (context, auth, _) {
          if (auth.isAuthenticated) {
            return const Scaffold(body: Center(child: Text('HOME MARKER')));
          }
          return const PatientLoginScreen();
        },
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  PatientAuthProvider buildProvider(_StubAuthRepository stub) =>
      PatientAuthProvider(
        repository: MockPatientRepository(),
        authRepository: stub,
      );

  testWidgets(
    'existing phone: request OTP, verify, and land on home (real navigation)',
    (tester) async {
      final stub = _StubAuthRepository()
        ..verifyResult = const OtpVerifyResult(
          auth: PatientAuthResponse(
            patientId: 'patient-2',
            clinicId: 'clinic-2',
            accessToken: 'access',
            refreshToken: 'refresh',
          ),
        );

      await tester.pumpWidget(_buildHarness(buildProvider(stub)));
      await tester.pumpAndSettle();

      expect(find.byType(PatientLoginScreen), findsOneWidget);

      await tester.enterText(
        _byDecorationLabel('Phone Number'),
        '9876543210',
      );
      await tester.tap(find.text('Request OTP'));
      await tester.pumpAndSettle();

      expect(find.text('Enter OTP'), findsOneWidget);

      await tester.enterText(_byDecorationLabel('Enter OTP'), '123456');
      await tester.tap(find.text('Verify & Login'));
      await tester.pumpAndSettle();

      expect(find.text('HOME MARKER'), findsOneWidget);
      expect(find.byType(PatientLoginScreen), findsNothing);
    },
  );

  testWidgets(
    'new phone: verify reveals the registration form in place (no navigation away)',
    (tester) async {
      final stub = _StubAuthRepository()
        ..verifyResult = const OtpVerifyResult(
          registrationRequired: true,
          registrationToken: 'reg-token-123',
        );

      await tester.pumpWidget(_buildHarness(buildProvider(stub)));
      await tester.pumpAndSettle();

      await tester.enterText(
        _byDecorationLabel('Phone Number'),
        '9990001111',
      );
      await tester.tap(find.text('Request OTP'));
      await tester.pumpAndSettle();

      await tester.enterText(_byDecorationLabel('Enter OTP'), '123456');
      await tester.tap(find.text('Verify & Login'));
      await tester.pumpAndSettle();

      expect(find.text('Patient Registration'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Clinic Invite Code'), findsOneWidget);
      // Still on the login/registration screen, not the home marker.
      expect(find.byType(PatientLoginScreen), findsOneWidget);
      expect(find.text('HOME MARKER'), findsNothing);
    },
  );

  testWidgets('shows a loading spinner while the OTP request is in flight', (
    tester,
  ) async {
    final gate = Completer<bool>();
    final stub = _StubAuthRepository()..requestOtpGate = gate;

    await tester.pumpWidget(_buildHarness(buildProvider(stub)));
    await tester.pumpAndSettle();

    await tester.enterText(_byDecorationLabel('Phone Number'), '9876543210');
    await tester.tap(find.text('Request OTP'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete(true);
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Enter OTP'), findsOneWidget);
  });

  testWidgets(
    'a failed OTP request shows an inline error and stays on step 1',
    (tester) async {
      final stub = _StubAuthRepository()..requestOtpResult = false;

      await tester.pumpWidget(_buildHarness(buildProvider(stub)));
      await tester.pumpAndSettle();

      await tester.enterText(_byDecorationLabel('Phone Number'), '9876543210');
      await tester.tap(find.text('Request OTP'));
      await tester.pumpAndSettle();

      expect(
        find.text('Unable to send OTP. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Enter OTP'), findsNothing);
    },
  );
}
