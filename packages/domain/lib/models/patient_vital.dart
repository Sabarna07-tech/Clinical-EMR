class PatientVital {
  String? id;
  String patientId;
  String vitalType; // weight, height, blood_pressure, pulse, temperature, spo2
  double value;
  double? value2; // e.g. diastolic for blood_pressure
  String unit; // kg, cm, mmHg, bpm, °C, %
  String sourceType; // doctor_app, patient_app, system
  String recordedAt;
  String enteredBy;
  String reviewStatus; // unreviewed, reviewed, flagged, ignored
  String? notes;
  int isDeleted;

  PatientVital({
    this.id,
    required this.patientId,
    required this.vitalType,
    required this.value,
    this.value2,
    required this.unit,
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
    'vital_type': vitalType,
    'value': value,
    'value2': value2,
    'unit': unit,
    'source_type': sourceType,
    'recorded_at': recordedAt,
    'entered_by': enteredBy,
    'review_status': reviewStatus,
    'notes': notes,
    'is_deleted': isDeleted,
  };

  factory PatientVital.fromMap(Map<String, dynamic> map) => PatientVital(
    id: map['id'],
    patientId: map['patient_id'] ?? 0,
    vitalType: map['vital_type'] ?? '',
    value: (map['value'] as num?)?.toDouble() ?? 0,
    value2: (map['value2'] as num?)?.toDouble(),
    unit: map['unit'] ?? '',
    sourceType: map['source_type'] ?? 'doctor_app',
    recordedAt: map['recorded_at'] ?? '',
    enteredBy: map['entered_by'] ?? 'doctor',
    reviewStatus: map['review_status'] ?? 'unreviewed',
    notes: map['notes'],
    isDeleted: map['is_deleted'] ?? 0,
  );
}


