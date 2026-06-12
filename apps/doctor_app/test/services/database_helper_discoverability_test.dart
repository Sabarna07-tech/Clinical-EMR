import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/clinic.dart';
import 'dart:convert';

void main() {
  late Database db;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<void> createV12Tables(Database db) async {
    await db.execute('''
      CREATE TABLE clinics (
        id TEXT PRIMARY KEY,
        clinic_name TEXT NOT NULL,
        clinic_address TEXT DEFAULT '',
        clinic_phone TEXT DEFAULT '',
        email TEXT,
        logo_path TEXT,
        consultation_fee REAL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        is_synced INTEGER DEFAULT 0,
        sync_status TEXT DEFAULT 'pending'
      )
    ''');
    
    await db.execute('''
      CREATE TABLE doctors (
        id TEXT PRIMARY KEY,
        clinic_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        qualification TEXT NOT NULL,
        specialization_code TEXT NOT NULL,
        specialization_label TEXT NOT NULL,
        custom_specialization TEXT,
        registration_number TEXT NOT NULL,
        phone TEXT,
        email TEXT,
        signature_path TEXT,
        preferred_prescription_language TEXT DEFAULT 'en',
        role TEXT DEFAULT 'doctor',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        is_synced INTEGER DEFAULT 0,
        sync_status TEXT DEFAULT 'pending',
        FOREIGN KEY (clinic_id) REFERENCES clinics (id) ON DELETE CASCADE
      )
    ''');
    
    await db.insert('clinics', {
      'id': 'c1',
      'clinic_name': 'Test Clinic',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });

    await db.insert('doctors', {
      'id': 'd1',
      'clinic_id': 'c1',
      'full_name': 'Dr. Test',
      'qualification': 'MBBS',
      'specialization_code': 'gen_med',
      'specialization_label': 'General Medicine',
      'registration_number': '12345',
      'created_at': DateTime.now().toIso8601String(),
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> upgradeToV13(Database db) async {
    // Clinics
    try { await db.execute('ALTER TABLE clinics ADD COLUMN map_display_address TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN city TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN state TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN pincode TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN geo_placeholder TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN clinic_timings TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN walk_in_supported INTEGER DEFAULT 1'); } catch (_) {}
    try { await db.execute('ALTER TABLE clinics ADD COLUMN appointment_only_flag INTEGER DEFAULT 0'); } catch (_) {}

    // Doctors
    try { await db.execute('ALTER TABLE doctors ADD COLUMN doctor_code TEXT DEFAULT ""'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN display_name TEXT DEFAULT ""'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN professional_bio TEXT DEFAULT ""'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN profile_photo_path TEXT'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN consultation_modes TEXT DEFAULT "in_person"'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN years_of_experience INTEGER'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN languages_supported TEXT DEFAULT "[\\"en\\"]"'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN discoverable_flag INTEGER DEFAULT 0'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN accepting_new_patients_flag INTEGER DEFAULT 1'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN default_consultation_duration_minutes INTEGER DEFAULT 15'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN specialty_tags TEXT DEFAULT "[]"'); } catch (_) {}
    try { await db.execute('ALTER TABLE doctors ADD COLUMN sub_specialty_tags TEXT'); } catch (_) {}
  }

  setUp(() async {
    db = await databaseFactory.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(
            version: 13,
            onCreate: (db, version) async {
              await createV12Tables(db);
            },
            onUpgrade: (db, oldVersion, newVersion) async {
               if (oldVersion < 13) {
                 await upgradeToV13(db);
               }
            }));
  });

  tearDown(() async {
    await db.close();
  });

  test('V12 to V13 DB Migration adds columns correctly', () async {
    await upgradeToV13(db);

    final clinicRecords = await db.query('clinics');
    expect(clinicRecords.length, 1);
    final clinic = Clinic.fromMap(clinicRecords.first);
    expect(clinic.walkInSupported, 1);
    expect(clinic.appointmentOnlyFlag, 0);
    expect(clinic.city, isNull);

    final doctorRecords = await db.query('doctors');
    expect(doctorRecords.length, 1);
    final doctor = Doctor.fromMap(doctorRecords.first);
    expect(doctor.discoverableFlag, 0);
    expect(doctor.acceptingNewPatientsFlag, 1);
    expect(doctor.consultationModes, 'in_person');
    expect(doctor.languagesSupported, '["en"]');
    expect(doctor.defaultConsultationDurationMinutes, 15);
  });

  test('Doctor discoverability model mapping', () {
    final doc = Doctor(
      id: 'd2',
      clinicId: 'c2',
      fullName: 'Dr. Specialized',
      displayName: 'Specialist Dr',
      qualification: 'MD',
      specializationCode: 'derma',
      specializationLabel: 'Dermatology',
      registrationNumber: '67890',
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
      professionalBio: 'Skin expert',
      discoverableFlag: 1,
      consultationModes: 'both',
      yearsOfExperience: 10,
      languagesSupported: jsonEncode(['en', 'es']),
    );

    final map = doc.toMap();
    expect(map['discoverable_flag'], 1);
    expect(map['professional_bio'], 'Skin expert');
    expect(map['consultation_modes'], 'both');
    expect(map['years_of_experience'], 10);
    expect(map['languages_supported'], '["en","es"]');

    final mappedDoc = Doctor.fromMap(map);
    expect(mappedDoc.displayName, 'Specialist Dr');
    expect(mappedDoc.professionalBio, 'Skin expert');
    expect(mappedDoc.discoverableFlag, 1);
    expect(mappedDoc.yearsOfExperience, 10);
    expect(mappedDoc.consultationModes, 'both');
    expect(mappedDoc.languagesSupported, '["en","es"]');
  });

  test('Clinic visibility model mapping', () {
    final clinic = Clinic(
      id: 'c2',
      clinicName: 'Test Skin Clinic',
      clinicAddress: '123 Fake St Main',
      clinicPhone: '555-0000',
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
      city: 'Metropolis',
      state: 'NY',
      mapDisplayAddress: '123 Fake St',
      walkInSupported: 0,
      appointmentOnlyFlag: 1,
    );

    final map = clinic.toMap();
    expect(map['city'], 'Metropolis');
    expect(map['state'], 'NY');
    expect(map['walk_in_supported'], 0);
    expect(map['appointment_only_flag'], 1);
    expect(map['map_display_address'], '123 Fake St');

    final mappedClinic = Clinic.fromMap(map);
    expect(mappedClinic.city, 'Metropolis');
    expect(mappedClinic.state, 'NY');
    expect(mappedClinic.walkInSupported, 0);
    expect(mappedClinic.appointmentOnlyFlag, 1);
    expect(mappedClinic.mapDisplayAddress, '123 Fake St');
  });
}
