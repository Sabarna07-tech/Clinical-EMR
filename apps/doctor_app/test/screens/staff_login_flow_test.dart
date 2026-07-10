import 'package:clinic_emr/providers/auth_provider.dart';
import 'package:clinic_emr/screens/staff_login_screen.dart';
import 'package:clinic_emr/services/api_staff_repository.dart';
import 'package:clinic_domain/models/staff.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stub staff repository: returns canned OTP-flow results and records how it
/// was called, so we can assert login routing without touching the network.
class _StubStaffRepository extends ApiStaffRepository {
  bool requestOtpResult = true;
  ClinicStaff? verifyResult;

  @override
  Future<bool> requestOtp({required String phone, String? clinicId}) async =>
      requestOtpResult;

  @override
  Future<ClinicStaff?> verifyOtp({
    required String phone,
    required String otp,
    String? clinicId,
  }) async => verifyResult;
}

Widget _buildHarness(AuthProvider authProvider) {
  return ChangeNotifierProvider<AuthProvider>.value(
    value: authProvider,
    child: const MaterialApp(home: StaffLoginScreen()),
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

  testWidgets('request OTP shows the OTP step and a confirmation snackbar', (
    tester,
  ) async {
    final staffRepo = _StubStaffRepository();
    final authProvider = AuthProvider(staffRepository: staffRepo);

    await tester.pumpWidget(_buildHarness(authProvider));
    await tester.pumpAndSettle();

    expect(find.text('Staff Login'), findsOneWidget);
    expect(find.text('Phone Number'), findsOneWidget);

    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Phone Number',
      ),
      '9000000000',
    );
    await tester.tap(find.text('Continue'));
    // Bounded pumps (not pumpAndSettle): the confirmation is a transient
    // SnackBar, and pumpAndSettle can run long enough to let it auto-dismiss
    // before the assertion runs.
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('Enter OTP'), findsOneWidget);
    expect(find.text('OTP sent. Please enter it to continue.'), findsOneWidget);
  });

  testWidgets('failed OTP request shows an inline error, stays on step 1', (
    tester,
  ) async {
    final staffRepo = _StubStaffRepository()..requestOtpResult = false;
    final authProvider = AuthProvider(staffRepository: staffRepo);

    await tester.pumpWidget(_buildHarness(authProvider));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Phone Number',
      ),
      '9000000000',
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Unable to send OTP. Please check phone number and try again.'),
      findsOneWidget,
    );
    expect(find.text('Enter OTP'), findsNothing);
  });

  testWidgets(
    'verifying OTP navigates to the PIN-setup screen (real navigation, not just a callback)',
    (tester) async {
      final staffRepo = _StubStaffRepository()
        ..verifyResult = ClinicStaff(
          id: 'staff-1',
          clinicId: 'clinic-1',
          name: 'Dr Test',
          role: 'Doctor',
          phone: '9000000000',
          email: 'doctor@test.local',
          permissions: const StaffPermissions(),
        );
      final authProvider = AuthProvider(staffRepository: staffRepo);

      await tester.pumpWidget(_buildHarness(authProvider));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField && w.decoration?.labelText == 'Phone Number',
        ),
        '9000000000',
      );
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == 'Enter OTP',
        ),
        '123456',
      );
      await tester.tap(find.text('Verify & Login'));
      await tester.pumpAndSettle();

      // No PIN set yet (mocked secure storage returns null) -> PIN setup, not
      // login screen; this is a real Navigator.pushReplacement, not a callback.
      expect(find.text('Set Your App PIN'), findsOneWidget);
      expect(find.byType(StaffLoginScreen), findsNothing);
    },
  );

  testWidgets('invalid OTP shows an error snackbar and stays on the OTP step', (
    tester,
  ) async {
    final staffRepo = _StubStaffRepository()..verifyResult = null;
    final authProvider = AuthProvider(staffRepository: staffRepo);

    await tester.pumpWidget(_buildHarness(authProvider));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Phone Number',
      ),
      '9000000000',
    );
    await tester.tap(find.text('Continue'));
    await tester.pump();
    // Clear the first ("OTP sent") SnackBar immediately — otherwise it keeps
    // "controlling" the ScaffoldMessenger and the second SnackBar below just
    // queues behind it instead of showing.
    ScaffoldMessenger.of(
      tester.element(find.byType(StaffLoginScreen)),
    ).removeCurrentSnackBar();
    await tester.pump();

    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Enter OTP',
      ),
      '000000',
    );
    await tester.tap(find.text('Verify & Login'));
    // Bounded pumps: same transient-SnackBar reasoning as above.
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Invalid OTP or staff member not found.'),
      findsOneWidget,
    );
    expect(find.byType(StaffLoginScreen), findsOneWidget);
  });
}
