import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/prescription_print_payload.dart';
import 'package:clinic_emr/services/local_passthrough_translation_service.dart';

void main() {
  group('LocalPassthroughTranslationService Tests', () {
    late LocalPassthroughTranslationService service;

    setUp(() {
      service = LocalPassthroughTranslationService();
    });

    test('isTranslationAvailable returns false for offline passthrough', () async {
      final available = await service.isTranslationAvailable();
      expect(available, isFalse);
    });

    test('translateText returns original string unchanged', () async {
      final result = await service.translateText('Hello', 'hi');
      expect(result, 'Hello');
    });

    test('translatePrescriptionPayload returns exact original payload', () async {
      final mockPayload = PrescriptionPrintPayload(
        doctor: const DoctorDisplay(
          name: 'Dr. Test',
          qualification: 'MBBS',
          specialization: 'General',
          registrationNumber: 'REG123',
          signaturePath: '',
        ),
        clinic: const ClinicDisplay(
          name: 'Test Clinic',
          address: '123 Test St',
          phone: '1234567890',
          logoPath: '',
        ),
        patient: const PatientDisplay(
          patientId: 'PT-01',
          name: 'John Doe',
          ageAndSex: '30 Yrs / Male',
          phone: '0987654321',
          date: '2023-10-27',
        ),
        content: const TranslatableContent(
          medicines: [
            TranslatableMedicine(
              originalName: 'Paracetamol',
              dosage: '500mg',
              frequency: '1-0-1',
              duration: '3 days',
              originalInstruction: 'After food',
            ),
          ],
          adviceLines: ['Drink water', 'Rest'],
          diagnosisSummary: 'Fever',
          followUpNote: 'Come back in 3 days',
        ),
        printLanguageCode: 'en',
      );

      final result = await service.translatePrescriptionPayload(mockPayload, 'hi');
      
      // Since it's a passthrough, the instance itself might be exactly the same or structurally equal.
      // We test the properties to ensure they weren't altered.
      expect(result.doctor.name, 'Dr. Test');
      expect(result.content.medicines.first.originalInstruction, 'After food');
      expect(result.content.adviceLines.length, 2);
      expect(result.content.diagnosisSummary, 'Fever');
    });
  });
}
