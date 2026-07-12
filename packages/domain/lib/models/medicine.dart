class Medicine {
  final String? medicineId;
  final String visitId;
  final String medicineName;
  final String dosage;
  final String frequency;
  final String duration;
  final String instructions;
  // Structured dosage builder additions (additive — default to '' so every
  // existing call site that doesn't pass them keeps compiling unchanged).
  final String composition;
  final String route;
  final String timing;
  final String quantity;

  Medicine({
    this.medicineId,
    required this.visitId,
    required this.medicineName,
    required this.dosage,
    required this.frequency,
    required this.duration,
    this.instructions = '',
    this.composition = '',
    this.route = '',
    this.timing = '',
    this.quantity = '',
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
      'composition': composition,
      'route': route,
      'timing': timing,
      'quantity': quantity,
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
      composition: map['composition'] ?? '',
      route: map['route'] ?? '',
      timing: map['timing'] ?? '',
      quantity: map['quantity'] ?? '',
    );
  }
}
