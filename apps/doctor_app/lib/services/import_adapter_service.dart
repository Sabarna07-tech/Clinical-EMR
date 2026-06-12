import 'dart:convert';
import 'package:clinic_domain/models/contract_models.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';

/// Import Adapter Layer (Phase 29)
///
/// Converts contract payloads into local database entries and review queues.
/// Handles:
/// - Payload validation
/// - Database insertion
/// - Audit logging
/// - Patient linking/creation
/// - Review queue management
class ImportAdapterService {
  static final ImportAdapterService _instance = ImportAdapterService._init();

  factory ImportAdapterService() {
    return _instance;
  }

  ImportAdapterService._init();

  /// Process a contract payload and store it in the appropriate inbound queue
  /// Returns the ID of the stored record or null if validation failed
  Future<int?> processContractPayload({
    required ContractPayload payload,
    String? sourceReference,
  }) async {
    // Validate payload
    final validationErrors = payload.validate();
    if (validationErrors.isNotEmpty) {
      throw ValidationException(
        'Payload validation failed: ${validationErrors.join(", ")}',
      );
    }

    try {
      switch (payload) {
        case PatientProfileUpdateRequest p:
          return _processPatientProfileUpdate(p, sourceReference);
        case AppointmentRequestPayload p:
          return _processAppointmentRequest(p, sourceReference);
        case UploadedRecordPayload p:
          return _processUploadedRecord(p, sourceReference);
        case PatientVitalsPayload p:
          return _processPatientVitals(p, sourceReference);
        case ReminderEventPayload p:
          return _processReminderEvent(p, sourceReference);
        default:
          throw AdapterException(
            'Unknown payload type: ${payload.runtimeType}',
          );
      }
    } catch (e) {
      await AuditService.logAction(
        entityType: 'contract_payload',
        entityId: '0',
        action: 'import_failed',
        summary: 'Failed to process ${payload.payloadType}: ${e.toString()}',
      );
      rethrow;
    }
  }

  Future<int?> _processPatientProfileUpdate(
    PatientProfileUpdateRequest payload,
    String? sourceReference,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Try to link to existing patient by external ID or phone
    String? linkedPatientId;
    if (payload.externalPatientId != null) {
      linkedPatientId = await _findPatientByExternalId(
        payload.externalPatientId!,
      );
    }
    if (linkedPatientId == null && payload.phone.isNotEmpty) {
      linkedPatientId = await _findPatientByPhone(payload.phone);
    }

    final recordMap = {
      'patient_id': linkedPatientId,
      'external_reference': payload.externalPatientId,
      'payload_json': jsonEncode(payload.toJson()),
      'source_type': 'patient_app',
      'review_status': 'pending',
      'created_at': now,
      'updated_at': now,
      'is_deleted': 0,
      'category': 'profile_update',
      'title': 'Patient Profile Update',
      'tags': jsonEncode(['profile', 'patient-submitted']),
    };

    final recordId = await db.insert('patient_profile_updates', recordMap);

    await AuditService.logAction(
      entityType: 'patient_profile_update',
      entityId: recordId.toString(),
      action: 'create',
      summary:
          'Ingested patient profile update via contract interface. Linked to patient $linkedPatientId',
    );

    return recordId;
  }

  Future<int?> _processAppointmentRequest(
    AppointmentRequestPayload payload,
    String? sourceReference,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Try to link to existing patient
    String? linkedPatientId;
    if (payload.externalPatientId != null) {
      linkedPatientId = await _findPatientByExternalId(
        payload.externalPatientId!,
      );
    }

    final recordMap = {
      'patient_id': linkedPatientId,
      'external_reference': payload.externalPatientId,
      'payload_json': jsonEncode(payload.toJson()),
      'source_type': 'patient_app',
      'review_status': 'pending',
      'created_at': now,
      'updated_at': now,
      'is_deleted': 0,
      'category': 'appointment_request',
      'title': 'Appointment Request - ${payload.reasonForVisit}',
      'tags': jsonEncode(['appointment', 'inbound-request']),
    };

    final recordId = await db.insert('patient_requests', recordMap);

    await AuditService.logAction(
      entityType: 'appointment_request',
      entityId: recordId.toString(),
      action: 'create',
      summary:
          'Ingested appointment request. Date: ${payload.preferredDate}, Reason: ${payload.reasonForVisit}',
    );

    return recordId;
  }

  Future<int?> _processUploadedRecord(
    UploadedRecordPayload payload,
    String? sourceReference,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Try to link to existing patient
    String? linkedPatientId;
    if (payload.externalPatientId != null) {
      linkedPatientId = await _findPatientByExternalId(
        payload.externalPatientId!,
      );
    }

    final recordMap = {
      'patient_id': linkedPatientId,
      'external_reference': payload.externalPatientId,
      'payload_json': jsonEncode(payload.toJson()),
      'source_type': 'patient_app',
      'review_status': 'pending',
      'created_at': now,
      'updated_at': now,
      'is_deleted': 0,
      'category': payload.category,
      'title': payload.title,
      'report_date': payload.recordDate,
      'file_path': payload.fileName,
      'tags': jsonEncode(['uploaded-record', payload.category]),
    };

    final recordId = await db.insert('inbound_records', recordMap);

    await AuditService.logAction(
      entityType: 'inbound_record',
      entityId: recordId.toString(),
      action: 'create',
      summary:
          'Ingested uploaded record: ${payload.title} (${payload.category})',
    );

    return recordId;
  }

  Future<int?> _processPatientVitals(
    PatientVitalsPayload payload,
    String? sourceReference,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Try to link to existing patient
    String? linkedPatientId;
    if (payload.externalPatientId != null) {
      linkedPatientId = await _findPatientByExternalId(
        payload.externalPatientId!,
      );
    }

    if (linkedPatientId == null) {
      // Cannot create vitals without a patient link
      throw AdapterException('Cannot process vitals without linked patient');
    }

    // Store in inbound_vitals for review first
    final inboundMap = {
      'patient_id': linkedPatientId,
      'external_reference': payload.externalPatientId,
      'payload_json': jsonEncode(payload.toJson()),
      'source_type': 'patient_app',
      'review_status': 'pending',
      'created_at': now,
      'updated_at': now,
      'is_deleted': 0,
      'category': 'vitals',
      'title': '${payload.vitalType} - ${payload.recordedAt.split('T')[0]}',
    };

    final inboundRecordId = await db.insert('inbound_vitals', inboundMap);

    await AuditService.logAction(
      entityType: 'inbound_vitals',
      entityId: inboundRecordId.toString(),
      action: 'create',
      summary:
          'Ingested patient vital: ${payload.vitalType} = ${payload.value} ${payload.unit} from ${payload.sourceDevice ?? "app"}',
    );

    return inboundRecordId;
  }

  Future<int?> _processReminderEvent(
    ReminderEventPayload payload,
    String? sourceReference,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Try to link to existing patient
    String? linkedPatientId;
    if (payload.externalPatientId != null) {
      linkedPatientId = await _findPatientByExternalId(
        payload.externalPatientId!,
      );
    }

    final recordMap = {
      'patient_id': linkedPatientId,
      'external_reference': payload.reminderId,
      'payload_json': jsonEncode(payload.toJson()),
      'source_type': 'patient_app',
      'review_status': 'acknowledged',
      'created_at': now,
      'updated_at': now,
      'is_deleted': 0,
      'category': 'reminder_event',
      'title': '${payload.reminderTitle} - ${payload.eventType}',
    };

    final recordId = await db.insert('communication_events', recordMap);

    await AuditService.logAction(
      entityType: 'reminder_event',
      entityId: recordId.toString(),
      action: 'create',
      summary:
          'Ingested reminder event: ${payload.reminderTitle} - ${payload.eventType}',
    );

    return recordId;
  }

  // Helper methods for patient linking

  /// Find patient by external patient ID (phone-based lookup for now)
  /// In a real system, you'd have an external_patient_id field in patients table
  Future<String?> _findPatientByExternalId(String externalId) async {
    // For now, use phone as external ID
    return _findPatientByPhone(externalId);
  }

  /// Find patient by phone number
  Future<String?> _findPatientByPhone(String phone) async {
    if (phone.isEmpty) return null;

    final db = await DatabaseHelper.instance.database;
    final result = await db.query(
      'patients',
      where: '(phone = ? OR alternate_mobile = ?) AND is_deleted = 0',
      whereArgs: [phone, phone],
      limit: 1,
    );

    if (result.isNotEmpty) {
      return result.first['patient_id']?.toString();
    }
    return null;
  }

  /// Use this to manually link an inbound record to a patient
  Future<void> linkInboundRecordToPatient({
    required String tableName,
    required String recordId,
    required String patientId,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    await db.update(
      tableName,
      {'patient_id': patientId, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [recordId],
    );

    await AuditService.logAction(
      entityType: 'inbound_record_link',
      entityId: recordId,
      action: 'update',
      summary: 'Linked $tableName record to patient $patientId',
    );
  }

  /// Accept an inbound record and promote it to a real entity
  /// This is called by the doctor via the UI after review
  Future<String?> acceptPatientProfileUpdate(String recordId) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    // Get the inbound record
    final result = await db.query(
      'patient_profile_updates',
      where: 'id = ?',
      whereArgs: [recordId],
    );

    if (result.isEmpty) return null;

    final record = result.first;
    final payloadJson = record['payload_json'] as String;
    final payload = PatientProfileUpdateRequest.fromJson(
      jsonDecode(payloadJson),
    );
    final patientId = record['patient_id']?.toString();

    // Update patient or create new one
    String finalPatientId;
    if (patientId != null && patientId.isNotEmpty) {
      // Update existing patient
      final existingPatient = await DatabaseHelper.instance
          .searchPatients(patientId.toString())
          .then((results) => results.isNotEmpty ? results.first : null);

      if (existingPatient != null) {
        final updatedPatient = existingPatient.copyWith(
          name: payload.name,
          age: payload.age,
          sex: payload.sex,
          phone: payload.phone,
          allergies: payload.allergies ?? '',
          profilePhotoPath: existingPatient.profilePhotoPath,
          alternateMobile: payload.alternateMobile,
          dateOfBirth: payload.dateOfBirth,
          bloodGroup: payload.bloodGroup,
          preferredLanguage: payload.preferredLanguage ?? 'en',
          addressLine: payload.addressLine,
          city: payload.city,
          state: payload.state,
          pincode: payload.pincode,
          emergencyContact: payload.emergencyContact,
          emergencyPhone: payload.emergencyPhone,
        );
        await DatabaseHelper.instance.updatePatient(updatedPatient);
        finalPatientId = patientId;
      } else {
        return null;
      }
    } else {
      // Create new patient
      final newPatient = Patient(
        name: payload.name,
        age: payload.age,
        sex: payload.sex,
        phone: payload.phone,
        address: payload.addressLine ?? '',
        createdAt: now,
        allergies: payload.allergies ?? '',
        alternateMobile: payload.alternateMobile,
        dateOfBirth: payload.dateOfBirth,
        bloodGroup: payload.bloodGroup,
        preferredLanguage: payload.preferredLanguage ?? 'en',
        addressLine: payload.addressLine,
        city: payload.city,
        state: payload.state,
        pincode: payload.pincode,
        emergencyContact: payload.emergencyContact,
        emergencyPhone: payload.emergencyPhone,
        profileSource: 'imported_from_patient_app',
      );
      finalPatientId = (await DatabaseHelper.instance.insertPatient(
        newPatient,
      )).toString();
    }

    // Mark inbound record as accepted
    await db.update(
      'patient_profile_updates',
      {'review_status': 'accepted', 'updated_at': now},
      where: 'id = ?',
      whereArgs: [recordId],
    );

    await AuditService.logAction(
      entityType: 'patient_profile_update',
      entityId: recordId,
      action: 'accept',
      summary:
          'Accepted patient profile update and merged with patient $finalPatientId',
    );

    return finalPatientId;
  }

  /// Accept an inbound vital and store it as a real vital record
  Future<String?> acceptPatientVital(String recordId) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    final result = await db.query(
      'inbound_vitals',
      where: 'id = ?',
      whereArgs: [recordId],
    );

    if (result.isEmpty) return null;

    final record = result.first;
    final payloadJson = record['payload_json'] as String;
    final payload = PatientVitalsPayload.fromJson(jsonDecode(payloadJson));
    final patientId = record['patient_id']?.toString();

    if (patientId == null || patientId.isEmpty) {
      throw AdapterException('Cannot accept vital without linked patient');
    }

    // Create vital record
    final vital = PatientVital(
      patientId: patientId,
      vitalType: payload.vitalType,
      value: payload.value,
      value2: payload.value2,
      unit: payload.unit,
      sourceType: payload.sourceDevice ?? 'patient_app',
      recordedAt: payload.recordedAt,
      enteredBy: 'patient_app',
      reviewStatus: 'reviewed',
      notes: payload.notes,
    );

    final vitalId = await DatabaseHelper.instance.insertVital(vital);

    // Mark inbound as accepted
    await db.update(
      'inbound_vitals',
      {'review_status': 'accepted', 'updated_at': now},
      where: 'id = ?',
      whereArgs: [recordId],
    );

    await AuditService.logAction(
      entityType: 'inbound_vitals',
      entityId: recordId,
      action: 'accept',
      summary: 'Accepted patient vital and created record $vitalId',
    );

    return vitalId.toString();
  }

  /// Reject an inbound record
  Future<void> rejectInboundRecord({
    required String tableName,
    required String recordId,
    required String rejectionReason,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toIso8601String();

    await db.update(
      tableName,
      {'review_status': 'rejected', 'updated_at': now},
      where: 'id = ?',
      whereArgs: [recordId],
    );

    await AuditService.logAction(
      entityType: 'inbound_record',
      entityId: recordId,
      action: 'reject',
      summary:
          'Rejected inbound record from $tableName. Reason: $rejectionReason',
    );
  }
}

/// Exception thrown during import adapter processing
class AdapterException implements Exception {
  final String message;
  AdapterException(this.message);

  @override
  String toString() => 'AdapterException: $message';
}

/// Exception thrown during payload validation
class ValidationException implements Exception {
  final String message;
  ValidationException(this.message);

  @override
  String toString() => 'ValidationException: $message';
}
