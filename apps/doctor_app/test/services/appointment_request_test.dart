import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_domain/models/appointment_request.dart';
import 'package:clinic_domain/models/doctor_availability.dart';
import 'dart:convert';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('AppointmentRequest model', () {
    test('toMap and fromMap round-trip', () {
      final now = DateTime.now().toIso8601String();
      final req = AppointmentRequest(
        id: '1',
        patientId: '42',
        requesterName: 'Arun Kumar',
        requesterPhone: '9876543210',
        preferredDate: '2026-03-15',
        preferredTimeRange: '10:00-12:00',
        specialty: 'General Medicine',
        reasonForVisit: 'Fever',
        sourceType: 'patient_app',
        status: 'pending',
        notes: 'Urgent',
        linkedAppointmentId: null,
        proposedNewSlot: null,
        createdAt: now,
        updatedAt: now,
      );

      final map = req.toMap();
      expect(map['requester_name'], 'Arun Kumar');
      expect(map['requester_phone'], '9876543210');
      expect(map['preferred_date'], '2026-03-15');
      expect(map['preferred_time_range'], '10:00-12:00');
      expect(map['specialty'], 'General Medicine');
      expect(map['reason_for_visit'], 'Fever');
      expect(map['source_type'], 'patient_app');
      expect(map['status'], 'pending');
      expect(map['notes'], 'Urgent');

      final restored = AppointmentRequest.fromMap(map);
      expect(restored.requesterName, 'Arun Kumar');
      expect(restored.status, 'pending');
      expect(restored.patientId, '42');
      expect(restored.preferredTimeRange, '10:00-12:00');
    });

    test('fromMap handles nulls with defaults', () {
      final map = <String, dynamic>{
        'requester_name': null,
        'requester_phone': null,
        'preferred_date': null,
        'preferred_time_range': null,
        'created_at': null,
        'updated_at': null,
      };

      final req = AppointmentRequest.fromMap(map);
      expect(req.requesterName, '');
      expect(req.status, 'pending');
      expect(req.sourceType, 'patient_app');
    });
  });

  group('DoctorAvailability model', () {
    test('toMap and fromMap round-trip', () {
      final now = DateTime.now().toIso8601String();
      final avail = DoctorAvailability(
        id: '1',
        doctorId: 'doc_123',
        workingDays: jsonEncode(['Mon', 'Tue', 'Wed']),
        clinicTimings: jsonEncode({'start': '09:00', 'end': '17:00'}),
        slotDurationMinutes: 20,
        bufferTimeMinutes: 10,
        maxAppointmentsPerSlot: 2,
        blockedDates: jsonEncode(['2026-03-20']),
        leaveDates: jsonEncode(['2026-04-01']),
        createdAt: now,
        updatedAt: now,
      );

      final map = avail.toMap();
      expect(map['doctor_id'], 'doc_123');
      expect(map['slot_duration_minutes'], 20);
      expect(map['buffer_time_minutes'], 10);
      expect(map['max_appointments_per_slot'], 2);

      final restored = DoctorAvailability.fromMap(map);
      expect(restored.doctorId, 'doc_123');
      expect(restored.slotDurationMinutes, 20);
      expect(restored.bufferTimeMinutes, 10);
      expect(restored.maxAppointmentsPerSlot, 2);

      final days = List<String>.from(jsonDecode(restored.workingDays));
      expect(days, ['Mon', 'Tue', 'Wed']);

      final timings =
          jsonDecode(restored.clinicTimings) as Map<String, dynamic>;
      expect(timings['start'], '09:00');
      expect(timings['end'], '17:00');
    });

    test('fromMap uses defaults when values missing', () {
      final map = <String, dynamic>{
        'doctor_id': 'doc_1',
        'created_at': '2026-01-01',
        'updated_at': '2026-01-01',
      };

      final avail = DoctorAvailability.fromMap(map);
      expect(avail.slotDurationMinutes, 15);
      expect(avail.bufferTimeMinutes, 5);
      expect(avail.maxAppointmentsPerSlot, 1);
    });
  });

  group('V14 DB Migration', () {
    late Database db;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            // Simulate creating the Phase 23 tables
            await db.execute('''
              CREATE TABLE appointment_requests (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER,
                requester_name TEXT NOT NULL,
                requester_phone TEXT NOT NULL,
                preferred_date TEXT NOT NULL,
                preferred_time_range TEXT NOT NULL,
                specialty TEXT,
                reason_for_visit TEXT,
                source_type TEXT DEFAULT 'patient_app',
                status TEXT DEFAULT 'pending',
                notes TEXT,
                linked_appointment_id INTEGER,
                proposed_new_slot TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE doctor_availability (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                doctor_id TEXT NOT NULL,
                working_days TEXT DEFAULT '["Mon","Tue","Wed","Thu","Fri","Sat"]',
                clinic_timings TEXT DEFAULT '{"start":"09:00","end":"17:00"}',
                slot_duration_minutes INTEGER DEFAULT 15,
                buffer_time_minutes INTEGER DEFAULT 5,
                max_appointments_per_slot INTEGER DEFAULT 1,
                blocked_dates TEXT,
                leave_dates TEXT,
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

    test('appointment_requests table supports CRUD', () async {
      final now = DateTime.now().toIso8601String();
      final id = await db.insert('appointment_requests', {
        'requester_name': 'Test Patient',
        'requester_phone': '1234567890',
        'preferred_date': '2026-03-15',
        'preferred_time_range': '09:00-10:00',
        'source_type': 'simulated',
        'status': 'pending',
        'created_at': now,
        'updated_at': now,
      });

      expect(id, greaterThan(0));

      final rows = await db.query(
        'appointment_requests',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(rows.length, 1);
      expect(rows.first['requester_name'], 'Test Patient');
      expect(rows.first['status'], 'pending');

      await db.update(
        'appointment_requests',
        {'status': 'approved'},
        where: 'id = ?',
        whereArgs: [id],
      );
      final updated = await db.query(
        'appointment_requests',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(updated.first['status'], 'approved');
    });

    test('doctor_availability table supports CRUD', () async {
      final now = DateTime.now().toIso8601String();
      final id = await db.insert('doctor_availability', {
        'doctor_id': 'doc_test',
        'slot_duration_minutes': 30,
        'buffer_time_minutes': 10,
        'max_appointments_per_slot': 2,
        'created_at': now,
        'updated_at': now,
      });

      expect(id, greaterThan(0));

      final rows = await db.query(
        'doctor_availability',
        where: 'id = ?',
        whereArgs: [id],
      );
      expect(rows.length, 1);
      expect(rows.first['doctor_id'], 'doc_test');
      expect(rows.first['slot_duration_minutes'], 30);
    });
  });
}
