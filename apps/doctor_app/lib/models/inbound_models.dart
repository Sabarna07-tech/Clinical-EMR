/// Base class providing standard intake fields for all inbound requests/records
abstract class InboundEntity {
  String? id;
  String? patientId; // nullable if the patient record isn't linked yet
  String? externalReference;
  String payloadJson;
  String sourceType;
  String reviewStatus; // pending, accepted, rejected, archived, needs_linking
  String? reviewedBy;
  String createdAt;
  String updatedAt;
  int isDeleted; // 0 or 1

  InboundEntity({
    this.id,
    this.patientId,
    this.externalReference,
    required this.payloadJson,
    required this.sourceType,
    this.reviewStatus = 'pending',
    this.reviewedBy,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'patient_id': patientId,
      'external_reference': externalReference,
      'payload_json': payloadJson,
      'source_type': sourceType,
      'review_status': reviewStatus,
      'reviewed_by': reviewedBy,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_deleted': isDeleted,
    };
  }

  void fromMapMixin(Map<String, dynamic> map) {
    id = map['id']?.toString();
    patientId = map['patient_id']?.toString();
    externalReference = map['external_reference']?.toString();
    payloadJson = map['payload_json']?.toString() ?? '{}';
    sourceType = map['source_type']?.toString() ?? 'patient_app';
    reviewStatus = map['review_status']?.toString() ?? 'pending';
    reviewedBy = map['reviewed_by']?.toString();
    createdAt = map['created_at']?.toString() ?? '';
    updatedAt = map['updated_at']?.toString() ?? '';
    isDeleted = map['is_deleted'] ?? 0;
  }
}

class PatientRequest extends InboundEntity {
  PatientRequest({
    super.id,
    super.patientId,
    super.externalReference,
    required super.payloadJson,
    required super.sourceType,
    super.reviewStatus = 'pending',
    super.reviewedBy,
    required super.createdAt,
    required super.updatedAt,
    super.isDeleted = 0,
  });

  factory PatientRequest.fromMap(Map<String, dynamic> map) {
    final entity = PatientRequest(
      payloadJson: map['payload_json'],
      sourceType: map['source_type'],
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
    );
    entity.fromMapMixin(map);
    return entity;
  }
}

class InboundRecord extends InboundEntity {
  InboundRecord({
    super.id,
    super.patientId,
    super.externalReference,
    required super.payloadJson,
    required super.sourceType,
    super.reviewStatus = 'pending',
    super.reviewedBy,
    required super.createdAt,
    required super.updatedAt,
    super.isDeleted = 0,
  });

  factory InboundRecord.fromMap(Map<String, dynamic> map) {
    final entity = InboundRecord(
      payloadJson: map['payload_json'],
      sourceType: map['source_type'],
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
    );
    entity.fromMapMixin(map);
    return entity;
  }
}

class InboundVitals extends InboundEntity {
  InboundVitals({
    super.id,
    super.patientId,
    super.externalReference,
    required super.payloadJson,
    required super.sourceType,
    super.reviewStatus = 'pending',
    super.reviewedBy,
    required super.createdAt,
    required super.updatedAt,
    super.isDeleted = 0,
  });

  factory InboundVitals.fromMap(Map<String, dynamic> map) {
    final entity = InboundVitals(
      payloadJson: map['payload_json'],
      sourceType: map['source_type'],
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
    );
    entity.fromMapMixin(map);
    return entity;
  }
}

class PatientProfileUpdate extends InboundEntity {
  PatientProfileUpdate({
    super.id,
    super.patientId,
    super.externalReference,
    required super.payloadJson,
    required super.sourceType,
    super.reviewStatus = 'pending',
    super.reviewedBy,
    required super.createdAt,
    required super.updatedAt,
    super.isDeleted = 0,
  });

  factory PatientProfileUpdate.fromMap(Map<String, dynamic> map) {
    final entity = PatientProfileUpdate(
      payloadJson: map['payload_json'],
      sourceType: map['source_type'],
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
    );
    entity.fromMapMixin(map);
    return entity;
  }
}

class CommunicationEvent extends InboundEntity {
  CommunicationEvent({
    super.id,
    super.patientId,
    super.externalReference,
    required super.payloadJson,
    required super.sourceType,
    super.reviewStatus = 'pending',
    super.reviewedBy,
    required super.createdAt,
    required super.updatedAt,
    super.isDeleted = 0,
  });

  factory CommunicationEvent.fromMap(Map<String, dynamic> map) {
    final entity = CommunicationEvent(
      payloadJson: map['payload_json'],
      sourceType: map['source_type'],
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
    );
    entity.fromMapMixin(map);
    return entity;
  }
}
