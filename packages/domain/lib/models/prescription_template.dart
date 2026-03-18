class PrescriptionTemplate {
  final String? id;
  final String diagnosisTemplateId;
  final String medicineMasterId;
  final String dosage;
  final String frequency;
  final String duration;
  final String instructions;

  PrescriptionTemplate({
    this.id,
    required this.diagnosisTemplateId,
    required this.medicineMasterId,
    required this.dosage,
    required this.frequency,
    required this.duration,
    required this.instructions,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'diagnosis_template_id': diagnosisTemplateId,
      'medicine_master_id': medicineMasterId,
      'dosage': dosage,
      'frequency': frequency,
      'duration': duration,
      'instructions': instructions,
    };
  }

  factory PrescriptionTemplate.fromMap(Map<String, dynamic> map) {
    return PrescriptionTemplate(
      id: map['id'],
      diagnosisTemplateId: map['diagnosis_template_id'],
      medicineMasterId: map['medicine_master_id'],
      dosage: map['dosage'] ?? '',
      frequency: map['frequency'] ?? '',
      duration: map['duration'] ?? '',
      instructions: map['instructions'] ?? '',
    );
  }
}


