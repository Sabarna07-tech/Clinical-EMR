class BloodGlucoseLog {
  String? id;
  String patientId;
  String glucoseType; // fasting, postprandial, random
  double value; // mg/dL
  String sourceType;
  String recordedAt;
  String enteredBy;
  String reviewStatus; // unreviewed, reviewed, flagged, ignored
  String? notes;
  int isDeleted;

  BloodGlucoseLog({
    this.id,
    required this.patientId,
    required this.glucoseType,
    required this.value,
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
    'glucose_type': glucoseType,
    'value': value,
    'source_type': sourceType,
    'recorded_at': recordedAt,
    'entered_by': enteredBy,
    'review_status': reviewStatus,
    'notes': notes,
    'is_deleted': isDeleted,
  };

  factory BloodGlucoseLog.fromMap(Map<String, dynamic> map) => BloodGlucoseLog(
    id: map['id'],
    patientId: map['patient_id'] ?? 0,
    glucoseType: map['glucose_type'] ?? 'random',
    value: (map['value'] as num?)?.toDouble() ?? 0,
    sourceType: map['source_type'] ?? 'doctor_app',
    recordedAt: map['recorded_at'] ?? '',
    enteredBy: map['entered_by'] ?? 'doctor',
    reviewStatus: map['review_status'] ?? 'unreviewed',
    notes: map['notes'],
    isDeleted: map['is_deleted'] ?? 0,
  );
}


