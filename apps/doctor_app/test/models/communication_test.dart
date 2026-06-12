import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_domain/models/patient_communication.dart';
import 'package:clinic_domain/models/reminder_template.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PatientCommunication model', () {
    test('toMap and fromMap round-trip', () {
      final c = PatientCommunication(
        patientId: '1', type: 'follow_up', title: 'Follow-Up',
        body: 'Please visit.', language: 'hi', status: 'draft',
        channel: 'sms_future', createdAt: '2026-03-12T10:00:00',
      );
      final map = c.toMap();
      expect(map['type'], 'follow_up');
      expect(map['language'], 'hi');
      expect(map['channel'], 'sms_future');

      final restored = PatientCommunication.fromMap(map);
      expect(restored.type, 'follow_up');
      expect(restored.title, 'Follow-Up');
      expect(restored.language, 'hi');
    });

    test('copyWith updates fields correctly', () {
      final c = PatientCommunication(
        patientId: '1', type: 'general', title: 'Hello',
        body: 'World', createdAt: '2026-03-12',
      );
      final updated = c.copyWith(status: 'queued', channel: 'whatsapp_future');
      expect(updated.status, 'queued');
      expect(updated.channel, 'whatsapp_future');
      expect(updated.title, 'Hello');
    });

    test('defaults are applied', () {
      final c = PatientCommunication(
        patientId: '1', type: 'general', title: 'T', body: 'B',
        createdAt: '2026-03-12',
      );
      expect(c.language, 'en');
      expect(c.status, 'draft');
      expect(c.channel, 'local_print');
      expect(c.sourceType, 'doctor_app');
    });
  });

  group('ReminderTemplateLibrary', () {
    test('has 6 templates', () {
      expect(ReminderTemplateLibrary.templates.length, 6);
    });

    test('getByType returns correct templates', () {
      final followUp = ReminderTemplateLibrary.getByType('follow_up');
      expect(followUp.length, 1);
      expect(followUp.first.id, 'follow_up_visit');

      final labTest = ReminderTemplateLibrary.getByType('lab_test');
      expect(labTest.length, 2); // lab_test + report_upload
    });

    test('getById returns correct template', () {
      final t = ReminderTemplateLibrary.getById('appointment_reminder');
      expect(t, isNotNull);
      expect(t!.type, 'appointment');
    });

    test('getById returns null for unknown id', () {
      expect(ReminderTemplateLibrary.getById('nonexistent'), isNull);
    });

    test('renderBody replaces placeholders', () {
      final t = ReminderTemplateLibrary.getById('follow_up_visit')!;
      final rendered = t.renderBody({
        'patient_name': 'John',
        'date': '2026-03-15',
        'doctor_name': 'Dr. Smith',
        'clinic_name': 'Test Clinic',
      });
      expect(rendered, contains('John'));
      expect(rendered, contains('2026-03-15'));
      expect(rendered, contains('Dr. Smith'));
      expect(rendered, contains('Test Clinic'));
    });
  });

  group('V18 Communication DB CRUD', () {
    late Database db;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE patient_communications (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER NOT NULL,
                type TEXT NOT NULL,
                title TEXT NOT NULL,
                body TEXT NOT NULL,
                language TEXT DEFAULT 'en',
                status TEXT DEFAULT 'draft',
                channel TEXT DEFAULT 'local_print',
                created_at TEXT NOT NULL,
                source_type TEXT DEFAULT 'doctor_app',
                is_deleted INTEGER DEFAULT 0
              )
            ''');
          },
        ),
      );
    });

    tearDown(() async { await db.close(); });

    test('insert and query communications', () async {
      final id = await db.insert('patient_communications', {
        'patient_id': 1, 'type': 'follow_up', 'title': 'Visit',
        'body': 'Please come.', 'language': 'en', 'status': 'draft',
        'channel': 'local_print', 'created_at': '2026-03-12T10:00:00',
      });
      expect(id, greaterThan(0));

      final rows = await db.query('patient_communications', where: 'patient_id = ?', whereArgs: [1]);
      expect(rows.length, 1);
      expect(rows.first['title'], 'Visit');
    });

    test('update communication status', () async {
      final id = await db.insert('patient_communications', {
        'patient_id': 1, 'type': 'medication', 'title': 'Meds',
        'body': 'Continue.', 'created_at': '2026-03-12',
      });

      await db.update('patient_communications', {'status': 'queued'}, where: 'id = ?', whereArgs: [id]);
      final rows = await db.query('patient_communications', where: 'id = ?', whereArgs: [id]);
      expect(rows.first['status'], 'queued');
    });
  });
}

