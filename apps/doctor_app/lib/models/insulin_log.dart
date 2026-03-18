class InsulinLog {
  String? id;
  String patientId;
  String insulinType; // basal, bolus, mixed, other
  double dose; // units
  String? brandName;
  String sourceType;
  String recordedAt;
  String enteredBy;
  String reviewStatus;
  String? notes;
  int isDeleted;

  InsulinLog({
    this.id,
    required this.patientId,
    required this.insulinType,
    required this.dose,
    this.brandName,
    this.sourceType = 'doctor_app',
    required this.recordedAt,
    this.enteredBy = 'doctor',
    this.reviewStatus = 'reviewed',
    this.notes,
    this.isDeleted = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'patient_id': patientId,
    'insulin_type': insulinType,
    'dose': dose,
    'brand_name': brandName,
    'source_type': sourceType,
    'recorded_at': recordedAt,
    'entered_by': enteredBy,
    'review_status': reviewStatus,
    'notes': notes,
    'is_deleted': isDeleted,
  };

  factory InsulinLog.fromMap(Map<String, dynamic> map) => InsulinLog(
    id: map['id'],
    patientId: map['patient_id'] ?? 0,
    insulinType: map['insulin_type'] ?? 'other',
    dose: (map['dose'] as num?)?.toDouble() ?? 0,
    brandName: map['brand_name'],
    sourceType: map['source_type'] ?? 'doctor_app',
    recordedAt: map['recorded_at'] ?? '',
    enteredBy: map['entered_by'] ?? 'doctor',
    reviewStatus: map['review_status'] ?? 'unreviewed',
    notes: map['notes'],
    isDeleted: map['is_deleted'] ?? 0,
  );
}


