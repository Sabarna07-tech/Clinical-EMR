class AppointmentRequest {
  String? id;
  String? patientId;
  String requesterName;
  String requesterPhone;
  String preferredDate; // YYYY-MM-DD
  String preferredTimeRange; // e.g. "10:00-12:00"
  String? specialty;
  String? reasonForVisit;
  String sourceType; // patient_app, walk_in, simulated
  String status; // pending, approved, rejected, reschedule_proposed, expired
  String? notes;
  String? linkedAppointmentId;
  String? proposedNewSlot;
  String createdAt;
  String updatedAt;

  AppointmentRequest({
    this.id,
    this.patientId,
    required this.requesterName,
    required this.requesterPhone,
    required this.preferredDate,
    required this.preferredTimeRange,
    this.specialty,
    this.reasonForVisit,
    this.sourceType = 'patient_app',
    this.status = 'pending',
    this.notes,
    this.linkedAppointmentId,
    this.proposedNewSlot,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'patient_id': patientId,
      'requester_name': requesterName,
      'requester_phone': requesterPhone,
      'preferred_date': preferredDate,
      'preferred_time_range': preferredTimeRange,
      'specialty': specialty,
      'reason_for_visit': reasonForVisit,
      'source_type': sourceType,
      'status': status,
      'notes': notes,
      'linked_appointment_id': linkedAppointmentId,
      'proposed_new_slot': proposedNewSlot,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory AppointmentRequest.fromMap(Map<String, dynamic> map) {
    return AppointmentRequest(
      id: map['id'],
      patientId: map['patient_id'],
      requesterName: map['requester_name'] ?? '',
      requesterPhone: map['requester_phone'] ?? '',
      preferredDate: map['preferred_date'] ?? '',
      preferredTimeRange: map['preferred_time_range'] ?? '',
      specialty: map['specialty'],
      reasonForVisit: map['reason_for_visit'],
      sourceType: map['source_type'] ?? 'patient_app',
      status: map['status'] ?? 'pending',
      notes: map['notes'],
      linkedAppointmentId: map['linked_appointment_id'],
      proposedNewSlot: map['proposed_new_slot'],
      createdAt: map['created_at'] ?? '',
      updatedAt: map['updated_at'] ?? '',
    );
  }
}


