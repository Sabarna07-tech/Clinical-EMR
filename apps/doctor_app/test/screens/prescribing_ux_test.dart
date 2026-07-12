import 'package:clinic_domain/models/staff.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_emr/providers/auth_provider.dart';
import 'package:clinic_emr/providers/prescription_language_provider.dart';
import 'package:clinic_emr/screens/add_visit_screen.dart';
import 'package:clinic_emr/services/api_clinical_safety_service.dart';
import 'package:clinic_emr/services/api_prescription_repository.dart';
import 'package:clinic_emr/services/api_visit_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Deterministic fake: no warnings, so it never obscures the quick-add UI
/// under test with a safety banner.
class _QuietSafetyService extends ApiClinicalSafetyService {
  @override
  Future<Map<String, dynamic>> checkPrescriptionSafety({
    required String patientId,
    required List<Map<String, dynamic>> medicines,
  }) async {
    return {'has_warnings': false, 'warnings': []};
  }
}

class _FakeVisitRepository extends ApiVisitRepository {
  @override
  Future<Map<String, dynamic>?> createVisit({
    required Visit visit,
    required String doctorId,
    required List<Medicine> prescriptions,
    String? clinicId,
  }) async {
    return {'id': 'visit-999'};
  }
}

/// Overrides the doctor-prescribing-profile reads with fixed data (no network
/// call, no session requirement) so the quick-add chips render deterministically.
class _FakePrescribingProfileRepository extends ApiPrescriptionRepository {
  @override
  Future<List<Map<String, dynamic>>> getFrequentMedicines({int limit = 10}) async {
    return [
      {
        'medicine_name': 'Amoxicillin 500mg',
        'dosage': '1 cap',
        'frequency': 'BD',
        'duration': '5 days',
        'route': 'Oral',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> listFavoriteMedicines() async {
    return [
      {
        'id': 'fav-1',
        'medicine_name': 'Cetirizine 10mg',
        'dosage': '1 tab',
        'frequency': 'OD',
        'duration': '5 days',
        'timing': 'Bedtime',
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> listPrescriptionTemplates() async => [];

  @override
  Future<Map<String, dynamic>> createPrescription(
    Map<String, dynamic> payload,
  ) async => {'id': 'rx-1'};

  @override
  Future<Map<String, dynamic>> signPrescription(String orderId) async {
    return {'status': 'signed', 'id': orderId};
  }
}

Widget _buildHarness({
  required ApiVisitRepository visitRepository,
  required ApiPrescriptionRepository prescriptionRepository,
  required ApiClinicalSafetyService safetyService,
  required String patientId,
}) {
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

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
      ChangeNotifierProvider<PrescriptionLanguageProvider>(
        create: (_) => PrescriptionLanguageProvider(),
      ),
    ],
    child: MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AddVisitScreen(
                    patientId: patientId,
                    visitRepository: visitRepository,
                    prescriptionRepository: prescriptionRepository,
                    safetyService: safetyService,
                  ),
                ),
              ),
              child: const Text('Open Add Visit'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const recordChannel = MethodChannel('com.llfbandit.record/messages');

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recordChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(recordChannel, null);
  });

  testWidgets(
    'frequent meds and favorites render as quick-add chips and one-tap add a fully-populated item',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          visitRepository: _FakeVisitRepository(),
          prescriptionRepository: _FakePrescribingProfileRepository(),
          safetyService: _QuietSafetyService(),
          patientId: 'patient-quickadd',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Add Visit'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prescription'));
      await tester.pumpAndSettle();

      expect(find.text('Your frequent meds'), findsOneWidget);
      expect(find.text('Favorites'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Amoxicillin 500mg'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Cetirizine 10mg'), findsOneWidget);

      expect(find.text('No medicines added yet.'), findsOneWidget);

      // One tap on a favorite adds a fully-populated row — no dialog needed.
      await tester.tap(find.widgetWithText(InputChip, 'Cetirizine 10mg'));
      await tester.pumpAndSettle();

      expect(find.text('No medicines added yet.'), findsNothing);
      // Appears twice: the quick-add chip (still tappable again) and the new
      // medicine list row it created.
      expect(find.text('Cetirizine 10mg'), findsNWidgets(2));
      expect(find.textContaining('1 tab | OD | 5 days'), findsOneWidget);
    },
  );

  testWidgets(
    'Add Medicine dialog exposes the structured dosage builder (timing chips, quantity, instructions)',
    (tester) async {
      await tester.pumpWidget(
        _buildHarness(
          visitRepository: _FakeVisitRepository(),
          prescriptionRepository: _FakePrescribingProfileRepository(),
          safetyService: _QuietSafetyService(),
          patientId: 'patient-structured-dosage',
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Add Visit'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Prescription'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Medicine'));
      await tester.pumpAndSettle();

      // Structured fields beyond the original dosage/route/frequency/duration.
      expect(find.text('Before food'), findsOneWidget);
      expect(find.text('After food'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Timing (e.g. After food)'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextField, 'Quantity to dispense (e.g. 10 tablets)'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextField, 'Instructions (Optional)'),
        findsOneWidget,
      );

      // Tapping a timing chip fills the timing field (scroll it into view
      // first — the dialog's content column is scrollable and taller than
      // the test viewport once the new structured-dosage fields are added).
      await tester.ensureVisible(find.text('After food'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('After food'));
      await tester.pump();
      final timingField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Timing (e.g. After food)'),
      );
      expect(timingField.controller?.text, 'After food');
    },
  );
}
