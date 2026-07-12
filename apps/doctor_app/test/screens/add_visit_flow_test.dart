import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/staff.dart';
import 'package:clinic_domain/models/visit.dart';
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

/// Deterministic fake: always reports a severe allergy warning, so the test
/// can drive the CDSS banner without a real backend.
class _FakeSafetyService extends ApiClinicalSafetyService {
  @override
  Future<Map<String, dynamic>> checkPrescriptionSafety({
    required String patientId,
    required List<Map<String, dynamic>> medicines,
  }) async {
    return {
      'has_warnings': true,
      'warnings': [
        {'severity': 'severe', 'message': 'Patient is allergic to Penicillin'},
      ],
    };
  }
}

class _FakeVisitRepository extends ApiVisitRepository {
  Visit? capturedVisit;

  @override
  Future<Map<String, dynamic>?> createVisit({
    required Visit visit,
    required String doctorId,
    required List<Medicine> prescriptions,
    String? clinicId,
  }) async {
    capturedVisit = visit;
    return {'id': 'visit-999'};
  }
}

class _FakePrescriptionRepository extends ApiPrescriptionRepository {
  String? signedOrderId;

  @override
  Future<Map<String, dynamic>> createPrescription(
    Map<String, dynamic> payload,
  ) async {
    return {'id': 'rx-1'};
  }

  @override
  Future<Map<String, dynamic>> signPrescription(String orderId) async {
    signedOrderId = orderId;
    return {'status': 'signed', 'id': orderId};
  }
}

Finder _fieldWithLabel(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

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

  // AddVisitScreen constructs an AudioRecorder() unconditionally; its native
  // channel isn't implemented in the test environment, so mock it inert.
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
    'add a medicine triggers the faked CDSS warning; save submits and signs the prescription',
    (tester) async {
      const patientId = 'test-patient-add-visit-flow';
      final visitRepository = _FakeVisitRepository();
      final prescriptionRepository = _FakePrescriptionRepository();

      await tester.pumpWidget(
        _buildHarness(
          visitRepository: visitRepository,
          prescriptionRepository: prescriptionRepository,
          safetyService: _FakeSafetyService(),
          patientId: patientId,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Add Visit'));
      await tester.pumpAndSettle();

      expect(find.text('New Visit'), findsOneWidget);

      await tester.enterText(
        _fieldWithLabel('Symptoms'),
        'Fever and cough for 3 days',
      );

      // Switch to the Prescription tab and add a medicine row.
      await tester.tap(find.text('Prescription'));
      await tester.pumpAndSettle();

      expect(find.text('No medicines added yet.'), findsOneWidget);

      await tester.tap(find.text('Add Medicine'));
      await tester.pumpAndSettle();

      final dialogFields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      // Keep the medicine name under 2 chars so the Autocomplete's own
      // options lookup (a real network search) never fires.
      await tester.enterText(dialogFields.at(0), 'P');
      await tester.enterText(dialogFields.at(1), '500mg');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // The medicine row rendered and the faked CDSS warning appeared.
      expect(find.text('No medicines added yet.'), findsNothing);
      expect(find.text('Clinical Safety Alerts'), findsOneWidget);
      expect(find.textContaining('allergic to Penicillin'), findsOneWidget);

      await tester.tap(find.text('Save Visit'));
      await tester.pumpAndSettle();

      // Save first offers to order lab tests; decline it to reach the
      // prescription-signing prompt.
      expect(find.text('Order lab tests?'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();

      // Save submits to the (faked) visit + prescription APIs and prompts to
      // sign; the visit content (symptoms) traveled with it.
      expect(find.text('Sign Prescription?'), findsOneWidget);
      expect(visitRepository.capturedVisit?.symptoms, 'Fever and cough for 3 days');
      expect(visitRepository.capturedVisit?.patientId, patientId);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Prescription Signed Successfully'), findsOneWidget);
      expect(prescriptionRepository.signedOrderId, 'rx-1');
    },
  );
}
