import 'dart:convert';
import 'package:clinic_domain/models/inbound_models.dart';
import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';

class InboundService {
  Future<List<PatientRequest>> fetchPendingPatientRequests() async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'patient_requests',
      where: 'review_status = ? AND is_deleted = 0',
      whereArgs: ['pending'],
      orderBy: 'created_at ASC',
    );
    return result.map((m) => PatientRequest.fromMap(m)).toList();
  }

  Future<void> acceptPatientRequest(PatientRequest req) async {
    final db = await DatabaseHelper.instance.database;
    // 1. Mark request as accepted
    final now = DateTime.now().toIso8601String();
    await db.update(
      'patient_requests',
      {
        'review_status': 'accepted',
        'updated_at': now,
        'reviewed_by': 'doctor', // Or specific user ID if auth is added
      },
      where: 'id = ?',
      whereArgs: [req.id],
    );

    // 2. Parse payload to create an Appointment
    // In a real scenario, the JSON would be strictly typed
    Map<String, dynamic> payload = jsonDecode(req.payloadJson);
    String appointmentDate =
        payload['appointment_date'] ?? now.substring(0, 10);
    String appointmentTime = payload['appointment_time'] ?? '10:00';
    String reason = payload['reason'] ?? 'Requested via app';

    final appointment = Appointment(
      patientId:
          req.patientId ??
          '0', // 0 as fallback, should be linked before accept in real UX
      appointmentDate: appointmentDate,
      appointmentTime: appointmentTime,
      status: 'booked',
      reason: reason,
      sourceType: req.sourceType,
      sourceReferenceId: req.externalReference ?? req.id.toString(),
      syncStatus: 'accepted',
      createdByRole: 'patient',
      lastReviewedAt: now,
      reviewStatus: 'accepted',
    );

    final newApptId = await db.insert('appointments', appointment.toMap());

    // 3. Log Audit
    await AuditService.logAction(
      entityType: 'patient_request',
      entityId: req.id!,
      action: 'accept',
      summary: 'Accepted patient request and created appointment $newApptId',
    );
  }

  Future<void> rejectPatientRequest(PatientRequest req, String reason) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Inject rejection reason back into payload or just update status
    Map<String, dynamic> payload = jsonDecode(req.payloadJson);
    payload['rejection_reason'] = reason;

    await db.update(
      'patient_requests',
      {
        'review_status': 'rejected',
        'updated_at': now,
        'reviewed_by': 'doctor',
        'payload_json': jsonEncode(payload),
      },
      where: 'id = ?',
      whereArgs: [req.id],
    );

    await AuditService.logAction(
      entityType: 'patient_request',
      entityId: req.id!,
      action: 'reject',
      summary: 'Rejected patient request. Reason: $reason',
    );
  }

  Future<void> linkInboundDataToPatient({
    required String inboundRecordId,
    required String table,
    required String patientId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    await db.update(
      table,
      {
        'patient_id': patientId,
        'review_status': 'pending', // After linking, it can be reviewed
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [inboundRecordId],
    );

    await AuditService.logAction(
      entityType: table,
      entityId: inboundRecordId,
      action: 'link',
      summary: 'Linked $table to patient $patientId',
    );
  }

  Future<void> archiveInboundItem(String id, String table) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    await db.update(
      table,
      {'review_status': 'archived', 'is_deleted': 1, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [id],
    );

    await AuditService.logAction(
      entityType: table,
      entityId: id,
      action: 'archive',
      summary: 'Archived and soft-deleted $table item',
    );
  }
}
