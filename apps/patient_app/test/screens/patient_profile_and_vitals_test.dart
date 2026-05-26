import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_domain/models/reminder_template.dart';
import 'package:clinic_ui_widgets/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:patient_app/providers/patient_auth_provider.dart';
import 'package:patient_app/providers/patient_dashboard_provider.dart';
import 'package:patient_app/screens/patient_profile_screen.dart';
import 'package:patient_app/screens/log_vitals_screen.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

// ---------------------------------------------------------------------------
// Fake repository that resolves immediately with deterministic data.
// ---------------------------------------------------------------------------
class _FakeMockPatientRepository extends MockPatientRepository {
  @override
  Future<Patient> getCurrentPatientProfile({String? patientId}) async =>
      Patient(
        patientId: 'mock-id-1',
        name: 'Arjun Sharma',
        age: 32,
        sex: 'M',
        phone: '+91 9876543210',
        address: 'Kolkata',
        createdAt: '2026-01-01',
        bloodGroup: 'O+',
        emergencyContact: 'Neha Sharma',
        emergencyPhone: '+91 9876501234',
        addressLine: 'Salt Lake, Kolkata',
      );

  @override
  Future<List<Appointment>> getUpcomingAppointments({
    String? patientId,
  }) async => [];

  @override
  Future<List<Appointment>> getPastAppointments({String? patientId}) async =>
      [];

  @override
  Future<List<Report>> getPatientRecords({String? patientId}) async => [];

  @override
  Future<List<ReminderTemplate>> getRecentReminders({
    String? patientId,
  }) async => [];

  @override
  Future<List<Doctor>> getAvailableDoctors(String clinicId) async => [];

  @override
  Future<bool> logVitalSign(PatientVital vital, {String? patientId}) async =>
      true;
}

// ---------------------------------------------------------------------------
// Helper: wraps a widget with the full provider + material app tree.
// ---------------------------------------------------------------------------
Widget _buildHarness(Widget child) {
  final repo = _FakeMockPatientRepository();
  final initialPatient = Patient(
    patientId: 'mock-id-1',
    name: 'Arjun Sharma',
    age: 32,
    sex: 'M',
    phone: '+91 9876543210',
    address: 'Kolkata',
    createdAt: '2026-01-01',
  );
  return MultiProvider(
    providers: [
      Provider<MockPatientRepository>(create: (_) => repo),
      ChangeNotifierProvider<PatientAuthProvider>(
        create: (_) =>
            PatientAuthProvider(repository: repo, initialUser: initialPatient),
      ),
      ChangeNotifierProvider<PatientDashboardProvider>(
        create: (context) => PatientDashboardProvider(
          repository: repo,
          authProvider: context.read<PatientAuthProvider>(),
        )..loadDashboard(),
      ),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: child),
  );
}

// ---------------------------------------------------------------------------
// PatientProfileScreen tests
// ---------------------------------------------------------------------------
void main() {
  group('PatientProfileScreen', () {
    testWidgets('renders AppBar with "Profile" title', (tester) async {
      await tester.pumpWidget(_buildHarness(const PatientProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('shows patient name after data loads', (tester) async {
      await tester.pumpWidget(_buildHarness(const PatientProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Arjun Sharma'), findsOneWidget);
    });

    testWidgets('shows ABHA ID card', (tester) async {
      await tester.pumpWidget(_buildHarness(const PatientProfileScreen()));
      await tester.pumpAndSettle();

      expect(find.text('ABHA ID'), findsOneWidget);
    });

    testWidgets('tapping "Edit Profile" shows edit profile dialog', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(_buildHarness(const PatientProfileScreen()));
      await tester.pumpAndSettle();

      final editButton = find.text('Edit Profile');
      await tester.dragUntilVisible(
        editButton,
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      expect(find.text('SAVE'), findsOneWidget);
    });

    testWidgets('tapping "Log Out" clears authenticated patient', (
      tester,
    ) async {
      await tester.pumpWidget(_buildHarness(const PatientProfileScreen()));
      await tester.pumpAndSettle();

      final logOutFinder = find.text('Log Out');
      await tester.ensureVisible(logOutFinder);
      await tester.pumpAndSettle();
      await tester.tap(logOutFinder);
      await tester.pumpAndSettle();

      final auth = tester
          .element(find.byType(PatientProfileScreen))
          .read<PatientAuthProvider>();
      expect(auth.isAuthenticated, isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // LogVitalsScreen tests
  // ---------------------------------------------------------------------------
  group('LogVitalsScreen', () {
    testWidgets('renders AppBar with "Log Vitals" title', (tester) async {
      await tester.pumpWidget(_buildHarness(const LogVitalsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Log Vitals'), findsOneWidget);
    });

    testWidgets('renders all four input fields', (tester) async {
      await tester.pumpWidget(_buildHarness(const LogVitalsScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(TextFormField), findsNWidgets(4));
    });

    testWidgets('renders "Save Vitals" button', (tester) async {
      await tester.pumpWidget(_buildHarness(const LogVitalsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Save Vitals'), findsOneWidget);
    });

    testWidgets(
      'shows validation errors when Save Vitals tapped with empty fields',
      (tester) async {
        await tester.pumpWidget(_buildHarness(const LogVitalsScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save Vitals'));
        await tester.pumpAndSettle();

        // At least one 'Required' error should appear
        expect(find.text('Required'), findsWidgets);
      },
    );

    testWidgets('submits successfully with valid vitals data', (tester) async {
      await tester.pumpWidget(_buildHarness(const LogVitalsScreen()));
      await tester.pumpAndSettle();

      // Fill fields in declaration order: Systolic, Diastolic, Glucose, Weight
      await tester.enterText(find.byType(TextFormField).at(0), '120');
      await tester.enterText(find.byType(TextFormField).at(1), '80');
      await tester.enterText(find.byType(TextFormField).at(2), '95');
      await tester.enterText(find.byType(TextFormField).at(3), '68.5');

      final saveBtn = find.text('Save Vitals');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);

      // Step through frames: mock futures resolve as microtasks (no delay),
      // so 3 pump() calls are enough to process all async state + render the
      // SnackBar before the Navigator.pop() animation fully plays out.
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // Success snackbar appears before the screen is popped
      expect(find.text('Vitals logged successfully.'), findsOneWidget);
    });
  });
}
