class Appointment {
  int? id;
  int patientId;
  String appointmentDate; // YYYY-MM-DD
  String appointmentTime; // HH:MM (24-hour)
  String status; // booked, arrived, in_consultation, completed, cancelled, no_show
  String? reason;
  String? notes;
  int? followUpFromVisitId;

  Appointment({
    this.id,
    required this.patientId,
    required this.appointmentDate,
    required this.appointmentTime,
    this.status = 'booked',
    this.reason,
    this.notes,
    this.followUpFromVisitId,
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
    };
  }

  factory Appointment.fromMap(Map<String, dynamic> map) {
    return Appointment(
      id: map['id'],
      patientId: map['patient_id'],
      appointmentDate: map['appointment_date'],
      appointmentTime: map['appointment_time'],
      status: map['status'] ?? 'booked',
      reason: map['reason'],
      notes: map['notes'],
      followUpFromVisitId: map['follow_up_from_visit_id'],
    );
  }
}
