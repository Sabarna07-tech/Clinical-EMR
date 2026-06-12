import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_emr/services/inbound_service.dart';
import 'package:clinic_domain/models/inbound_models.dart';
import 'package:clinic_domain/models/patient.dart';

import 'package:path/path.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    // Ensure clean database for tests
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'clinic_emr.db');
    await databaseFactory.deleteDatabase(path);
  });

  group('Inbound Service and Database Migration Tests', () {
    late InboundService inboundService;

    setUp(() async {
      inboundService = InboundService();
      final db = await DatabaseHelper.instance.database;
      await db.delete('patient_requests');
      await db.delete('appointments');
      await db.delete('audit_log');
      await db.delete('patients');
    });

    test(
      'PatientRequests table and source_type exists after initialization',
      () async {
        // Access the real initialized DB from the Singleton (which runs V12 migrations)
        final instanceDb = await DatabaseHelper.instance.database;

        // Check if inbound tables exist
        var res = await instanceDb.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='patient_requests'",
        );
        expect(
          res.isNotEmpty,
          true,
          reason: 'patient_requests table should exist',
        );

        res = await instanceDb.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='communication_events'",
        );
        expect(
          res.isNotEmpty,
          true,
          reason: 'communication_events table should exist',
        );

        // Check if source_type column exists on appointments
        var tableInfo = await instanceDb.rawQuery(
          "PRAGMA table_info(appointments)",
        );
        bool hasSourceType = tableInfo.any(
          (column) => column['name'] == 'source_type',
        );
        expect(
          hasSourceType,
          true,
          reason: 'appointments table should have source_type column',
        );
      },
    );

    test(
      'InboundService fetchPendingPatientRequests returns empty initially',
      () async {
        final reqs = await inboundService.fetchPendingPatientRequests();
        expect(reqs, isEmpty);
      },
    );

    test(
      'InboundService acceptPatientRequest converts to Appointment',
      () async {
        final db = await DatabaseHelper.instance.database;

        // 1. Create a patient
        final patient = Patient(
          name: 'John Doe Inbound',
          age: 30,
          sex: 'Male',
          phone: '123456',
          address: '',
          createdAt: DateTime.now().toIso8601String(),
        );
        final patientId = await DatabaseHelper.instance.insertPatient(patient);
        final patientIdStr = patientId.toString();

        // 2. Insert a raw Patient Request
        final payload = {
          'appointment_date': '2025-01-01',
          'appointment_time': '10:30',
          'reason': 'Checkup',
        };

        final req = PatientRequest(
          id: 'req-accept-1',
          patientId: patientIdStr,
          externalReference: 'WEB_123',
          payloadJson: jsonEncode(payload),
          sourceType: 'patient_app',
          createdAt: DateTime.now().toIso8601String(),
          updatedAt: DateTime.now().toIso8601String(),
        );

        await db.insert('patient_requests', req.toMap());

        // Ensure it's pending
        var pending = await inboundService.fetchPendingPatientRequests();
        expect(pending.where((p) => p.id == req.id).length, 1);

        // 3. Accept the request
        await inboundService.acceptPatientRequest(req);

        // Ensure it's no longer pending
        pending = await inboundService.fetchPendingPatientRequests();
        expect(pending.where((p) => p.id == req.id).length, 0);

        // 4. Verify the Appointment was created
        final appointments = await DatabaseHelper.instance
            .getAppointmentsForPatient(patientIdStr);
        expect(appointments.isNotEmpty, true);
        final newAppt = appointments.first;
        expect(newAppt.appointmentDate, '2025-01-01');
        expect(newAppt.appointmentTime, '10:30');
        expect(newAppt.reason, 'Checkup');
        expect(newAppt.sourceType, 'patient_app');
        expect(newAppt.sourceReferenceId, 'WEB_123');
        expect(newAppt.syncStatus, 'accepted');

        // 5. Verify Audit Log
        final audits = await db.query(
          'audit_log',
          where: 'entity_type = ? AND action = ?',
          whereArgs: ['patient_request', 'accept'],
        );
        expect(audits.isNotEmpty, true);
        expect(audits.last['entity_id'], req.id);
      },
    );

    test(
      'InboundService rejectPatientRequest updates status and reason',
      () async {
        final db = await DatabaseHelper.instance.database;

        final payload = {'reason': 'Invalid test'};
        final req = PatientRequest(
          id: 'req-reject-1',
          payloadJson: jsonEncode(payload),
          sourceType: 'patient_app',
          createdAt: DateTime.now().toIso8601String(),
          updatedAt: DateTime.now().toIso8601String(),
        );
        await db.insert('patient_requests', req.toMap());

        await inboundService.rejectPatientRequest(req, 'Doctor is unavailable');

        final rejectedReq = await db.query(
          'patient_requests',
          where: 'id = ?',
          whereArgs: [req.id],
        );
        expect(rejectedReq.first['review_status'], 'rejected');
        final updatedPayload = jsonDecode(
          rejectedReq.first['payload_json'] as String,
        );
        expect(updatedPayload['rejection_reason'], 'Doctor is unavailable');
      },
    );

    test('InboundService archiveInboundItem soft deletes', () async {
      final db = await DatabaseHelper.instance.database;

      final req = PatientRequest(
        id: 'req-archive-1',
        payloadJson: '{}',
        sourceType: 'patient_app',
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );
      await db.insert('patient_requests', req.toMap());

      await inboundService.archiveInboundItem(req.id!, 'patient_requests');

      final archivedReq = await db.query(
        'patient_requests',
        where: 'id = ?',
        whereArgs: [req.id],
      );
      expect(archivedReq.first['review_status'], 'archived');
      expect(archivedReq.first['is_deleted'], 1);
    });
  });
}
