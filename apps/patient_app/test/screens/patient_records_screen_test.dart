import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_ui_widgets/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:patient_app/providers/patient_auth_provider.dart';
import 'package:patient_app/providers/patient_dashboard_provider.dart';
import 'package:patient_app/screens/patient_records_screen.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

/// Fails the first records fetch, then succeeds — lets the test drive
/// PatientRecordsScreen through its error+retry path without needing a real
/// network failure.
class _FlakyRecordsRepository extends MockPatientRepository {
  int callCount = 0;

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
      );

  @override
  Future<List<Report>> getPatientRecords({String? patientId}) async {
    callCount++;
    if (callCount == 1) {
      throw Exception('Session expired');
    }
    return [
      Report(
        patientId: patientId ?? 'mock-id-1',
        filePath: 'reports/lab-1.pdf',
        reportType: 'CBC Report',
        date: '2026-01-05',
        category: 'lab_report',
      ),
    ];
  }

  @override
  Future<List<Report>> getPatientVisits(String patientId) async => [];
}

/// Deterministic fake: returns a fixed, non-empty records list.
class _FakeRecordsRepository extends MockPatientRepository {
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
      );

  @override
  Future<List<Report>> getPatientRecords({String? patientId}) async => [
    Report(
      patientId: patientId ?? 'mock-id-1',
      filePath: 'reports/lab-1.pdf',
      reportType: 'CBC Report',
      date: '2026-01-05',
      category: 'lab_report',
    ),
    Report(
      patientId: patientId ?? 'mock-id-1',
      filePath: 'reports/xray-1.jpg',
      reportType: 'Chest X-Ray',
      date: '2025-12-20',
      category: 'xray',
    ),
  ];

  @override
  Future<List<Report>> getPatientVisits(String patientId) async => [];
}

/// Deterministic fake: returns no records and no visits at all.
class _EmptyRecordsRepository extends MockPatientRepository {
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
      );

  @override
  Future<List<Report>> getPatientRecords({String? patientId}) async => [];

  @override
  Future<List<Report>> getPatientVisits(String patientId) async => [];
}

Widget _buildHarness(Widget child, MockPatientRepository repo) {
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
        // Deliberately no ..loadDashboard() here: the screen's own
        // AsyncStateView triggers the first fetch, and we want that to be the
        // one that fails in this test.
        create: (context) => PatientDashboardProvider(
          repository: repo,
          authProvider: context.read<PatientAuthProvider>(),
        ),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: child,
    ),
  );
}

void main() {
  testWidgets(
    'shows friendly error + Retry on a failed fetch, then recovers on retry',
    (tester) async {
      final repo = _FlakyRecordsRepository();
      await tester.pumpWidget(
        _buildHarness(const PatientRecordsScreen(), repo),
      );
      await tester.pumpAndSettle();

      // First fetch failed: friendly message + Retry, not a raw exception.
      expect(
        find.text('Could not load your records. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('Session expired'), findsNothing);
      expect(find.text('CBC Report'), findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      // Retry succeeds: the record renders, error is gone.
      expect(repo.callCount, 2);
      expect(find.text('CBC Report'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    },
  );

  testWidgets('renders the records list from a fake service', (tester) async {
    await tester.pumpWidget(
      _buildHarness(const PatientRecordsScreen(), _FakeRecordsRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('CBC Report'), findsOneWidget);
    expect(find.text('Chest X-Ray'), findsOneWidget);
    expect(find.text('Lab Report · 2026-01-05'), findsOneWidget);
    expect(find.text('No records yet'), findsNothing);
  });

  testWidgets('shows the empty state when there are no records or visits', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildHarness(const PatientRecordsScreen(), _EmptyRecordsRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('No records yet'), findsOneWidget);
    expect(
      find.text('Upload your first report or prescription to begin.'),
      findsOneWidget,
    );
  });
}
