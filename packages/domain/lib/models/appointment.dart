class Appointment {
  String? id;
  String patientId;
  String appointmentDate; // YYYY-MM-DD
  String appointmentTime; // HH:MM (24-hour)
  String
  status; // booked, arrived, in_consultation, completed, cancelled, no_show
  String? reason;
  String? notes;
  String? followUpFromVisitId;

  // Source-Aware Fields
  String
  sourceType; // doctor_app, clinic_staff, patient_app, imported, ai_generated, system
  String? sourceReferenceId;
  String
  syncStatus; // local_only, pending_review, accepted, rejected, synced_future
  String? createdByRole;
  String? lastReviewedAt;
  String? reviewStatus;

  Appointment({
    this.id,
    required this.patientId,
    required this.appointmentDate,
    required this.appointmentTime,
    this.status = 'booked',
    this.reason,
    this.notes,
    this.followUpFromVisitId,
    this.sourceType = 'doctor_app',
    this.sourceReferenceId,
    this.syncStatus = 'local_only',
    this.createdByRole,
    this.lastReviewedAt,
    this.reviewStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'patient_id': patientId,
      'appointment_date': appointmentDate,
      'appointment_time': appointmentTime,
      'status': status,
      'reason': reason,
      'notes': notes,
      'follow_up_from_visit_id': followUpFromVisitId,
      'source_type': sourceType,
      'source_reference_id': sourceReferenceId,
      'sync_status': syncStatus,
      'created_by_role': createdByRole,
      'last_reviewed_at': lastReviewedAt,
      'review_status': reviewStatus,
    };
  }

  factory Appointment.fromMap(Map<String, dynamic> map) {
    return Appointment(
      id: map['id']?.toString(),
      patientId: map['patient_id']?.toString() ?? '',
      appointmentDate: map['appointment_date']?.toString() ?? '',
      appointmentTime: map['appointment_time']?.toString() ?? '',
      status: map['status']?.toString() ?? 'booked',
      reason: map['reason']?.toString(),
      notes: map['notes']?.toString(),
      followUpFromVisitId: map['follow_up_from_visit_id']?.toString(),
      sourceType: map['source_type']?.toString() ?? 'doctor_app',
      sourceReferenceId: map['source_reference_id']?.toString(),
      syncStatus: map['sync_status']?.toString() ?? 'local_only',
      createdByRole: map['created_by_role']?.toString(),
      lastReviewedAt: map['last_reviewed_at']?.toString(),
      reviewStatus: map['review_status']?.toString(),
    );
  }
}
