import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_ui_widgets/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:patient_app/providers/patient_auth_provider.dart';
import 'package:patient_app/providers/patient_dashboard_provider.dart';
import 'package:patient_app/screens/booking_success_screen.dart';
import 'package:patient_app/screens/doctor_booking_screen.dart';
import 'package:patient_app/screens/doctor_discovery_screen.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

/// The default MockPatientRepository already returns two doctors under
/// clinic-1 and per-doctor slot lists — sync the session to that clinic so
/// the discovery screen has real data to book against.
Widget _buildHarness() {
  final repo = MockPatientRepository()
    ..updateSessionContext(clinicId: 'clinic-1', patientId: 'mock-id-1');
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
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: const DoctorDiscoveryScreen(),
    ),
  );
}

void main() {
  testWidgets(
    'booking flow: pick a doctor, pick a slot, confirm, and land on the success screen',
    (tester) async {
      await tester.pumpWidget(_buildHarness());
      await tester.pumpAndSettle();

      expect(find.text('Dr. Nisha Kapoor'), findsOneWidget);
      expect(find.text('Dr. Arjun Sen'), findsOneWidget);

      await tester.tap(find.text('Dr. Nisha Kapoor'));
      await tester.pumpAndSettle();

      // Real navigation: the booking screen for that doctor is now showing.
      expect(find.byType(DoctorBookingScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Book Appointment'), findsOneWidget);
      expect(find.text('Dr. Nisha Kapoor'), findsOneWidget);

      // Pick whichever slot is offered first — MockPatientRepository varies
      // the slot list by weekday (see getAvailableSlots), so don't hardcode
      // a specific time here.
      final firstSlotButton = find.byType(OutlinedButton).first;
      expect(firstSlotButton, findsOneWidget);
      final slotTime = tester
          .widget<Text>(
            find.descendant(of: firstSlotButton, matching: find.byType(Text)),
          )
          .data!;
      await tester.tap(firstSlotButton);
      await tester.pump();

      // The reason field sits below the fold in the scrolling ListView —
      // reveal it before typing into it.
      final reasonField = find.byType(TextField);
      await tester.dragUntilVisible(
        reasonField,
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      await tester.enterText(reasonField, 'Chest pain for two days');

      final confirmButton = find.text('Confirm Booking');
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      // Real navigation to the success screen, with the right details.
      expect(find.byType(BookingSuccessScreen), findsOneWidget);
      expect(find.byType(DoctorBookingScreen), findsNothing);
      expect(find.text('Booking Confirmed'), findsOneWidget);
      expect(find.textContaining('Dr. Nisha Kapoor'), findsOneWidget);
      expect(find.textContaining(slotTime), findsOneWidget);
    },
  );
}
