import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/prescription_print_payload.dart';
import 'package:clinic_emr/services/gemini_translation_service.dart';

void main() {
  group('GeminiTranslationService Unit Tests', () {
    test('isTranslationAvailable returns false when API key is null', () async {
      final service = GeminiTranslationService(apiKeyProvider: () async => null);
      final available = await service.isTranslationAvailable();
      expect(available, isFalse);
    });

    test('isTranslationAvailable returns true when API key is valid', () async {
      final service = GeminiTranslationService(apiKeyProvider: () async => 'valid_key');
      final available = await service.isTranslationAvailable();
      expect(available, isTrue);
    });

    test('translatePrescriptionPayload returns original if target language is en', () async {
      final service = GeminiTranslationService(apiKeyProvider: () async => 'valid_key');
      final mockPayload = _buildMockPayload();
      
      final result = await service.translatePrescriptionPayload(mockPayload, 'en');
      expect(result, equals(mockPayload));
    });

    test('translatePrescriptionPayload returns original if API key is missing', () async {
      final service = GeminiTranslationService(apiKeyProvider: () async => '');
      final mockPayload = _buildMockPayload();
      
      final result = await service.translatePrescriptionPayload(mockPayload, 'hi');
      // Should fallback to the exact same payload cleanly
      expect(result, equals(mockPayload));
    });
  });
}

PrescriptionPrintPayload _buildMockPayload() {
  return const PrescriptionPrintPayload(
    doctor: DoctorDisplay(
      name: 'Dr. Test',
      qualification: 'MBBS',
      specialization: 'General',
      registrationNumber: 'REG123',
      signaturePath: '',
    ),
    clinic: ClinicDisplay(
      name: 'Test Clinic',
      address: '123 Test St',
      phone: '1234567890',
      logoPath: '',
    ),
    patient: PatientDisplay(
      patientId: 'PT-01',
      name: 'John Doe',
      ageAndSex: '30 Yrs / Male',
      phone: '0987654321',
      date: '2023-10-27',
    ),
    content: TranslatableContent(
      medicines: [
        TranslatableMedicine(
          originalName: 'Paracetamol',
          dosage: '500mg',
          frequency: '1-0-1',
          duration: '3 days',
          originalInstruction: 'After food',
        ),
      ],
      adviceLines: ['Drink plenty of water'],
      diagnosisSummary: 'Viral Fever',
      followUpNote: 'Come back in 3 days',
    ),
    printLanguageCode: 'en',
  );
}
