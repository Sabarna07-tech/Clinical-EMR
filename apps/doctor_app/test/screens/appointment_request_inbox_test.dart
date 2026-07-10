import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_emr/providers/appointment_provider.dart';
import 'package:clinic_emr/screens/appointment_request_inbox_screen.dart';
import 'package:clinic_emr/services/api_appointment_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeAppointmentRepository extends ApiAppointmentRepository {
  _FakeAppointmentRepository(this.items);

  List<Appointment> items;
  bool shouldFail = false;
  String? lastActionedId;
  bool actionResult = true;

  @override
  void updateSession({String? clinicId}) {}

  @override
  Future<List<Appointment>> getAppointments({
    String? status,
    String? doctorId,
  }) async {
    if (shouldFail) {
      throw Exception('network down');
    }
    return items;
  }

  @override
  Future<bool> approveAppointment(String id) async {
    lastActionedId = id;
    if (actionResult) {
      final idx = items.indexWhere((a) => a.id == id);
      if (idx != -1) items[idx].status = 'approved';
    }
    return actionResult;
  }

  @override
  Future<bool> rejectAppointment(String id) async {
    lastActionedId = id;
    if (actionResult) {
      final idx = items.indexWhere((a) => a.id == id);
      if (idx != -1) items[idx].status = 'rejected';
    }
    return actionResult;
  }
}

Appointment _pendingRequest({String id = '1'}) => Appointment(
  id: id,
  patientId: 'patient-$id',
  appointmentDate: '2026-03-10',
  appointmentTime: '10:00',
  status: 'pending',
  reason: 'Fever',
  sourceType: 'patient_app',
  syncStatus: 'synced_future',
  createdByRole: 'patient',
);

// Mirrors how the screen is actually reached in the app: pushed from another
// screen, not mounted as the route root.
Widget _buildHarness(_FakeAppointmentRepository repo) {
  return ChangeNotifierProvider<AppointmentProvider>(
    create: (_) => AppointmentProvider(repository: repo)
      ..updateSession(doctorId: 'doc-1', clinicId: 'clinic-1'),
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AppointmentRequestInboxScreen(),
                ),
              ),
              child: const Text('Open Inbox'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders a pending request and approving it moves it to Processed', (
    tester,
  ) async {
    final repo = _FakeAppointmentRepository([_pendingRequest()]);
    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Inbox'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Pending ('), findsOneWidget);
    expect(find.text('Patient patient-1'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(repo.lastActionedId, '1');
    expect(find.text('Request approved'), findsOneWidget);

    // Switch to the Processed tab: the same request now shows there, with no
    // action buttons.
    await tester.tap(find.text('Processed (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Patient patient-1'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });

  testWidgets('rejecting a request updates its row and shows a confirmation', (
    tester,
  ) async {
    final repo = _FakeAppointmentRepository([_pendingRequest(id: '2')]);
    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Inbox'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reject'));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(repo.lastActionedId, '2');
    expect(find.text('Request rejected'), findsOneWidget);
  });

  testWidgets('empty pending inbox shows the empty state', (tester) async {
    final repo = _FakeAppointmentRepository(const []);
    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Inbox'));
    await tester.pumpAndSettle();

    expect(find.text('No Requests'), findsOneWidget);
    expect(find.text('No pending appointment requests'), findsOneWidget);
  });

  testWidgets('a failed fetch shows the friendly error message', (
    tester,
  ) async {
    final repo = _FakeAppointmentRepository(const [])..shouldFail = true;
    await tester.pumpWidget(_buildHarness(repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Inbox'));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not load appointment requests. Please try again.'),
      findsOneWidget,
    );
  });
}
