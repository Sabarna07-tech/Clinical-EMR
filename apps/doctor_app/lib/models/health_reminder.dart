class HealthReminder {
  String? id;
  String patientId;
  String reminderType; // medication, glucose_check, bp_check, follow_up, custom
  String title;
  String? description;
  String scheduledAt;
  String status; // pending, completed, skipped, expired
  String sourceType;
  String? notes;
  int isDeleted;

  HealthReminder({
    this.id,
    required this.patientId,
    required this.reminderType,
    required this.title,
    this.description,
    required this.scheduledAt,
    this.status = 'pending',
    this.sourceType = 'doctor_app',
    this.notes,
    this.isDeleted = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'patient_id': patientId,
    'reminder_type': reminderType,
    'title': title,
    'description': description,
    'scheduled_at': scheduledAt,
    'status': status,
    'source_type': sourceType,
    'notes': notes,
    'is_deleted': isDeleted,
  };

  factory HealthReminder.fromMap(Map<String, dynamic> map) => HealthReminder(
    id: map['id'],
    patientId: map['patient_id'] ?? 0,
    reminderType: map['reminder_type'] ?? 'custom',
    title: map['title'] ?? '',
    description: map['description'],
    scheduledAt: map['scheduled_at'] ?? '',
    status: map['status'] ?? 'pending',
    sourceType: map['source_type'] ?? 'doctor_app',
    notes: map['notes'],
    isDeleted: map['is_deleted'] ?? 0,
  );
}


