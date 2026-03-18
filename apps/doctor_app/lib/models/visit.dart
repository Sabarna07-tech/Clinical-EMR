class Visit {
  final String? visitId;
  final String patientId;
  final String date;
  final String symptoms;
  final String diagnosis;
  final String notes;
  final String advice;
  final String investigation;

  Visit({
    this.visitId,
    required this.patientId,
    required this.date,
    required this.symptoms,
    required this.diagnosis,
    this.notes = '',
    this.advice = '',
    this.investigation = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'visit_id': visitId,
      'patient_id': patientId,
      'date': date,
      'symptoms': symptoms,
      'diagnosis': diagnosis,
      'notes': notes,
      'advice': advice,
      'investigation': investigation,
    };
  }

  factory Visit.fromMap(Map<String, dynamic> map) {
    return Visit(
      visitId: map['visit_id'],
      patientId: map['patient_id'],
      date: map['date'],
      symptoms: map['symptoms'],
      diagnosis: map['diagnosis'],
      notes: map['notes'] ?? '',
      advice: map['advice'] ?? '',
      investigation: map['investigation'] ?? '',
    );
  }
}

