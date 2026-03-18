class BmiLog {
  String? id;
  String patientId;
  double weight; // kg
  double height; // cm
  double bmi; // computed
  String sourceType;
  String recordedAt;
  String enteredBy;
  String reviewStatus;
  String? notes;
  int isDeleted;

  BmiLog({
    this.id,
    required this.patientId,
    required this.weight,
    required this.height,
    required this.bmi,
    this.sourceType = 'doctor_app',
    required this.recordedAt,
    this.enteredBy = 'doctor',
    this.reviewStatus = 'reviewed',
    this.notes,
    this.isDeleted = 0,
  });

  static double computeBmi(double weightKg, double heightCm) {
    if (heightCm <= 0) return 0;
    final heightM = heightCm / 100;
    return double.parse((weightKg / (heightM * heightM)).toStringAsFixed(1));
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'patient_id': patientId,
    'weight': weight,
    'height': height,
    'bmi': bmi,
    'source_type': sourceType,
    'recorded_at': recordedAt,
    'entered_by': enteredBy,
    'review_status': reviewStatus,
    'notes': notes,
    'is_deleted': isDeleted,
  };

  factory BmiLog.fromMap(Map<String, dynamic> map) => BmiLog(
    id: map['id'],
    patientId: map['patient_id'] ?? 0,
    weight: (map['weight'] as num?)?.toDouble() ?? 0,
    height: (map['height'] as num?)?.toDouble() ?? 0,
    bmi: (map['bmi'] as num?)?.toDouble() ?? 0,
    sourceType: map['source_type'] ?? 'doctor_app',
    recordedAt: map['recorded_at'] ?? '',
    enteredBy: map['entered_by'] ?? 'doctor',
    reviewStatus: map['review_status'] ?? 'unreviewed',
    notes: map['notes'],
    isDeleted: map['is_deleted'] ?? 0,
  );
}


