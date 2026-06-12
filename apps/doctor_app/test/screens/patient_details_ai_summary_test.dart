import 'package:clinic_domain/models/staff.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_emr/providers/auth_provider.dart';
import 'package:clinic_emr/screens/patient_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Patient buildPatient() {
    return Patient(
      patientId: '11111111-1111-1111-1111-111111111111',
      name: 'Test Patient',
      age: 42,
      sex: 'Male',
      phone: '9999999999',
      address: 'Kolkata',
      createdAt: DateTime.now().toIso8601String(),
    );
  }

  Widget buildApp({required AuthProvider authProvider}) {
    return ChangeNotifierProvider<AuthProvider>.value(
      value: authProvider,
      child: MaterialApp(home: PatientDetailsScreen(patient: buildPatient())),
    );
  }

  testWidgets('renders AI clinical copilot section and premium CTA button', (
    WidgetTester tester,
  ) async {
    final authProvider = AuthProvider(
      initialUser: ClinicStaff(
        id: 'staff-1',
        clinicId: 'clinic-1',
        name: 'Dr Test',
        role: 'Doctor',
        phone: '9000000000',
        email: 'doctor@test.local',
        permissions: const StaffPermissions(),
      ),
    );

    await tester.pumpWidget(buildApp(authProvider: authProvider));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('AI Clinical Copilot'), findsOneWidget);
    expect(find.text('✨ Generate AI Clinical Summary'), findsOneWidget);
  });

  testWidgets('shows snackbar when clinic session is missing', (
    WidgetTester tester,
  ) async {
    final authProvider = AuthProvider();

    await tester.pumpWidget(buildApp(authProvider: authProvider));
    await tester.pump(const Duration(milliseconds: 400));

    final button = find.widgetWithText(
      FilledButton,
      '✨ Generate AI Clinical Summary',
    );
    final summaryButton = tester.widget<FilledButton>(button);
    summaryButton.onPressed?.call();
    await tester.pump();

    expect(
      find.text('Clinic session is missing. Please log in again.'),
      findsOneWidget,
    );
  });
}
