import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/clinic.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    final rawDb = await DatabaseHelper.instance.database;
    await rawDb.delete('clinics');
    await rawDb.delete('doctors');
  });

  group('DatabaseHelper Profile CRUD', () {
    test('Can save and retrieve Clinic Profile', () async {
      final db = DatabaseHelper.instance;
      final now = DateTime.now().toIso8601String();
      
      final clinic = Clinic(
        id: 'test_clinic_1',
        clinicName: 'Test Clinic',
        clinicAddress: '123 Main St',
        clinicPhone: '555-0100',
        createdAt: now,
        updatedAt: now,
      );

      await db.saveClinicProfile(clinic);

      final fetched = await db.getClinicProfile();
      expect(fetched, isNotNull);
      expect(fetched!.clinicName, 'Test Clinic');
      expect(fetched.clinicPhone, '555-0100');
    });

    test('Can save and retrieve Doctor Profile', () async {
      final db = DatabaseHelper.instance;
      final now = DateTime.now().toIso8601String();
      
      final doctor = Doctor(
        id: 'test_doc_1',
        clinicId: 'test_clinic_1',
        fullName: 'Dr. Jane Smith',
        displayName: 'Dr. Jane',
        qualification: 'MBBS, MD',
        specializationCode: 'CARDIO',
        specializationLabel: 'Cardiologist',
        registrationNumber: 'MED123',
        createdAt: now,
        updatedAt: now,
      );

      await db.saveDoctorProfile(doctor);

      final fetched = await db.getActiveDoctor();
      expect(fetched, isNotNull);
      expect(fetched!.fullName, 'Dr. Jane Smith');
      expect(fetched.specializationCode, 'CARDIO');
      expect(fetched.registrationNumber, 'MED123');
    });
  });
}
