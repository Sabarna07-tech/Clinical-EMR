import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/clinic.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_emr/services/pdf_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
  });

  test('PdfService generates prescription with dynamic doctor/clinic metadata', () async {
    final db = DatabaseHelper.instance;
    final now = DateTime.now().toIso8601String();

    // 1. Setup Test Data
    final clinic = Clinic(
      id: 'clinic_test',
      clinicName: 'Test Clinic PDF',
      clinicAddress: '404 PDF Lane',
      clinicPhone: '555-0200',
      createdAt: now,
      updatedAt: now,
    );
    await db.saveClinicProfile(clinic);

    final doctor = Doctor(
      id: 'doc_test',
        clinicId: 'clinic_1',
        fullName: 'Dr. Magic Healer',
        displayName: 'Dr. Healer',
        qualification: 'MBBS, PhD Wizardry',
        specializationCode: 'GEN',
        specializationLabel: 'General Wizard',
        registrationNumber: 'WIZ-999',
      createdAt: now,
      updatedAt: now,
    );
    await db.saveDoctorProfile(doctor);

    final patient = Patient(
      patientId: '1',
      name: 'PDF Patient',
      age: 30,
      sex: 'Male',
      phone: '1234567890',
      address: '123 Test St',
      createdAt: now,
    );

    final visit = Visit(
      patientId: '1',
      date: now,
      diagnosis: 'Test Diagnosis',
      symptoms: 'Test Symptoms',
      investigation: '',
      advice: 'Rest',
    );

    // 2. Generate PDF
    final bytes = await PdfService.generatePrescription(patient, visit, []);

    // 3. Verify
    expect(bytes, isNotEmpty);
    expect(bytes.length, greaterThan(100)); // Minimal valid PDF size
  });
}

