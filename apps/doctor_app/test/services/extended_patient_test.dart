import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_preferences.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Extended Patient model', () {
    test('toMap and fromMap round-trip with all fields', () {
      final now = DateTime.now().toIso8601String();
      final patient = Patient(
        patientId: '1',
        name: 'Arun Kumar',
        age: 35,
        sex: 'Male',
        phone: '9876543210',
        address: '123 Main St',
        createdAt: now,
        allergies: 'Penicillin',
        profilePhotoPath: '/photos/arun.jpg',
        alternateMobile: '8765432109',
        dateOfBirth: '1991-05-15',
        bloodGroup: 'O+',
        preferredLanguage: 'hi',
        addressLine: '456 Secondary Rd',
        city: 'Kolkata',
        state: 'West Bengal',
        pincode: '700001',
        emergencyContact: 'Priya Kumar',
        emergencyPhone: '7654321098',
        profileSource: 'entered_by_doctor',
      );

      final map = patient.toMap();
      expect(map['name'], 'Arun Kumar');
      expect(map['blood_group'], 'O+');
      expect(map['preferred_language'], 'hi');
      expect(map['city'], 'Kolkata');
      expect(map['state'], 'West Bengal');
      expect(map['pincode'], '700001');
      expect(map['emergency_contact'], 'Priya Kumar');
      expect(map['emergency_phone'], '7654321098');
      expect(map['profile_source'], 'entered_by_doctor');
      expect(map['date_of_birth'], '1991-05-15');

      final restored = Patient.fromMap(map);
      expect(restored.name, 'Arun Kumar');
      expect(restored.bloodGroup, 'O+');
      expect(restored.preferredLanguage, 'hi');
      expect(restored.city, 'Kolkata');
      expect(restored.emergencyContact, 'Priya Kumar');
      expect(restored.profileSource, 'entered_by_doctor');
    });

    test('fromMap uses defaults for missing extended fields', () {
      final map = <String, dynamic>{
        'patient_id': 2,
        'name': 'Test',
        'age': 25,
        'sex': 'Female',
        'phone': '9123456789',
        'address': 'Addr',
        'created_at': '2026-01-01',
      };

      final patient = Patient.fromMap(map);
      expect(patient.allergies, '');
      expect(patient.preferredLanguage, 'en');
      expect(patient.profileSource, 'entered_by_doctor');
      expect(patient.bloodGroup, isNull);
      expect(patient.city, isNull);
      expect(patient.emergencyContact, isNull);
    });

    test('copyWith creates correct copy', () {
      final original = Patient(
        patientId: '1',
        name: 'Test',
        age: 30,
        sex: 'Male',
        phone: '9111222333',
        address: 'Addr',
        createdAt: '2026-01-01',
      );

      final updated = original.copyWith(
        bloodGroup: 'B+',
        city: 'Mumbai',
        preferredLanguage: 'mr',
      );

      expect(updated.patientId, '1');
      expect(updated.name, 'Test');
      expect(updated.bloodGroup, 'B+');
      expect(updated.city, 'Mumbai');
      expect(updated.preferredLanguage, 'mr');
      expect(updated.phone, '9111222333');
    });
  });

  group('PatientPreferences model', () {
    test('toMap and fromMap round-trip', () {
      final now = DateTime.now().toIso8601String();
      final prefs = PatientPreferences(
        id: '1',
        patientId: '42',
        preferredLanguage: 'bn',
        communicationMode: 'sms',
        allowReminders: 0,
        allowFollowUpMessages: 1,
        allowReportNotifications: 0,
        consentStatus: 'granted',
        shareRecordsPreference: 'with_consent',
        createdAt: now,
        updatedAt: now,
      );

      final map = prefs.toMap();
      expect(map['patient_id'], '42');
      expect(map['preferred_language'], 'bn');
      expect(map['communication_mode'], 'sms');
      expect(map['allow_reminders'], 0);
      expect(map['consent_status'], 'granted');

      final restored = PatientPreferences.fromMap(map);
      expect(restored.patientId, '42');
      expect(restored.communicationMode, 'sms');
      expect(restored.allowReminders, 0);
      expect(restored.consentStatus, 'granted');
    });

    test('fromMap uses defaults for missing fields', () {
      final map = <String, dynamic>{
        'patient_id': 1,
        'created_at': '2026-01-01',
        'updated_at': '2026-01-01',
      };

      final prefs = PatientPreferences.fromMap(map);
      expect(prefs.preferredLanguage, 'en');
      expect(prefs.communicationMode, 'phone');
      expect(prefs.allowReminders, 1);
      expect(prefs.allowFollowUpMessages, 1);
      expect(prefs.allowReportNotifications, 1);
    });
  });

  group('V15 DB Migration', () {
    late Database db;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE patients (
                patient_id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                age INTEGER NOT NULL,
                sex TEXT NOT NULL,
                phone TEXT NOT NULL,
                address TEXT NOT NULL,
                created_at TEXT NOT NULL,
                allergies TEXT DEFAULT "",
                is_deleted INTEGER DEFAULT 0,
                deleted_at TEXT,
                updated_at TEXT,
                profile_photo_path TEXT,
                alternate_mobile TEXT,
                date_of_birth TEXT,
                blood_group TEXT,
                preferred_language TEXT DEFAULT 'en',
                address_line TEXT,
                city TEXT,
                state TEXT,
                pincode TEXT,
                emergency_contact TEXT,
                emergency_phone TEXT,
                profile_source TEXT DEFAULT 'entered_by_doctor'
              )
            ''');
            await db.execute('''
              CREATE TABLE patient_preferences (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER NOT NULL,
                preferred_language TEXT DEFAULT 'en',
                communication_mode TEXT DEFAULT 'phone',
                allow_reminders INTEGER DEFAULT 1,
                allow_follow_up_messages INTEGER DEFAULT 1,
                allow_report_notifications INTEGER DEFAULT 1,
                consent_status TEXT,
                share_records_preference TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
          },
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('extended patients table supports new columns', () async {
      final id = await db.insert('patients', {
        'name': 'Test Patient',
        'age': 30,
        'sex': 'Male',
        'phone': '9876543210',
        'address': '123 Test St',
        'created_at': '2026-01-01',
        'blood_group': 'A+',
        'city': 'Delhi',
        'pincode': '110001',
        'emergency_contact': 'Family',
        'emergency_phone': '8765432109',
        'profile_source': 'entered_by_doctor',
      });

      expect(id, greaterThan(0));

      final rows = await db.query(
        'patients',
        where: 'patient_id = ?',
        whereArgs: [id],
      );
      expect(rows.first['blood_group'], 'A+');
      expect(rows.first['city'], 'Delhi');
      expect(rows.first['pincode'], '110001');
      expect(rows.first['emergency_contact'], 'Family');
      expect(rows.first['profile_source'], 'entered_by_doctor');
    });

    test('patient_preferences table supports CRUD', () async {
      final now = DateTime.now().toIso8601String();
      final id = await db.insert('patient_preferences', {
        'patient_id': 1,
        'preferred_language': 'hi',
        'communication_mode': 'whatsapp_future',
        'allow_reminders': 0,
        'created_at': now,
        'updated_at': now,
      });

      expect(id, greaterThan(0));

      final rows = await db.query(
        'patient_preferences',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(rows.first['communication_mode'], 'whatsapp_future');
      expect(rows.first['allow_reminders'], 0);

      await db.update(
        'patient_preferences',
        {'communication_mode': 'sms'},
        where: 'id = ?',
        whereArgs: [id],
      );
      final updated = await db.query(
        'patient_preferences',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(updated.first['communication_mode'], 'sms');
    });
  });
}
