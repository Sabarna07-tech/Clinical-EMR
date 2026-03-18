class Medicine {
  final String? medicineId;
  final String visitId;
  final String medicineName;
  final String dosage;
  final String frequency;
  final String duration;
  final String instructions;

  Medicine({
    this.medicineId,
    required this.visitId,
    required this.medicineName,
    required this.dosage,
    required this.frequency,
    required this.duration,
    this.instructions = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'medicine_id': medicineId,
      'visit_id': visitId,
      'medicine_name': medicineName,
      'dosage': dosage,
      'frequency': frequency,
      'duration': duration,
      'instructions': instructions,
    };
  }

  factory Medicine.fromMap(Map<String, dynamic> map) {
    return Medicine(
      medicineId: map['medicine_id'],
      visitId: map['visit_id'],
      medicineName: map['medicine_name'],
      dosage: map['dosage'],
      frequency: map['frequency'],
      duration: map['duration'],
      instructions: map['instructions'] ?? '',
    );
  }
}

