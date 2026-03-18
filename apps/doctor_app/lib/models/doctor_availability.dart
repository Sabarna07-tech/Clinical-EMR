class DoctorAvailability {
  String? id;
  String doctorId;
  String workingDays; // JSON list e.g. '["Mon","Tue","Wed","Thu","Fri","Sat"]'
  String clinicTimings; // JSON e.g. '{"start":"09:00","end":"17:00"}'
  int slotDurationMinutes;
  int bufferTimeMinutes;
  int maxAppointmentsPerSlot;
  String? blockedDates; // JSON list of YYYY-MM-DD
  String? leaveDates; // JSON list of YYYY-MM-DD
  String createdAt;
  String updatedAt;

  DoctorAvailability({
    this.id,
    required this.doctorId,
    this.workingDays = '["Mon","Tue","Wed","Thu","Fri","Sat"]',
    this.clinicTimings = '{"start":"09:00","end":"17:00"}',
    this.slotDurationMinutes = 15,
    this.bufferTimeMinutes = 5,
    this.maxAppointmentsPerSlot = 1,
    this.blockedDates,
    this.leaveDates,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'doctor_id': doctorId,
      'working_days': workingDays,
      'clinic_timings': clinicTimings,
      'slot_duration_minutes': slotDurationMinutes,
      'buffer_time_minutes': bufferTimeMinutes,
      'max_appointments_per_slot': maxAppointmentsPerSlot,
      'blocked_dates': blockedDates,
      'leave_dates': leaveDates,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory DoctorAvailability.fromMap(Map<String, dynamic> map) {
    return DoctorAvailability(
      id: map['id'],
      doctorId: map['doctor_id'] ?? '',
      workingDays: map['working_days'] ?? '["Mon","Tue","Wed","Thu","Fri","Sat"]',
      clinicTimings: map['clinic_timings'] ?? '{"start":"09:00","end":"17:00"}',
      slotDurationMinutes: map['slot_duration_minutes'] ?? 15,
      bufferTimeMinutes: map['buffer_time_minutes'] ?? 5,
      maxAppointmentsPerSlot: map['max_appointments_per_slot'] ?? 1,
      blockedDates: map['blocked_dates'],
      leaveDates: map['leave_dates'],
      createdAt: map['created_at'] ?? '',
      updatedAt: map['updated_at'] ?? '',
    );
  }
}

