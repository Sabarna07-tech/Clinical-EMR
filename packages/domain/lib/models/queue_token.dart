/// A single OPD queue token: one patient's place in a doctor's (or the
/// clinic's general) queue for one service day.
///
/// Lifecycle: waiting -> called -> in_service -> completed, with
/// skipped/no_show as side branches that can be re-queued back to waiting.
///
/// [position] and [estimatedWaitMinutes] are only populated by the
/// "my token" / now-serving endpoints (0 = next up or being served); they
/// are null on plain list/create responses.
class QueueToken {
  final String? id;
  final String? clinicId;
  final String? doctorId;
  final String? patientId;
  final String? patientName;
  final String? appointmentId;
  final String? visitId;
  final String serviceDate;
  final int tokenNumber;
  final String status; // waiting | called | in_service | completed | skipped | no_show
  final String priority; // normal | urgent
  final String? notes;
  final String? issuedAt;
  final String? calledAt;
  final String? servedAt;
  final String? completedAt;
  final int? position;
  final double? estimatedWaitMinutes;

  const QueueToken({
    this.id,
    this.clinicId,
    this.doctorId,
    this.patientId,
    this.patientName,
    this.appointmentId,
    this.visitId,
    required this.serviceDate,
    required this.tokenNumber,
    this.status = 'waiting',
    this.priority = 'normal',
    this.notes,
    this.issuedAt,
    this.calledAt,
    this.servedAt,
    this.completedAt,
    this.position,
    this.estimatedWaitMinutes,
  });

  bool get isActive => status == 'waiting' || status == 'called';
  bool get isTerminal => status == 'completed';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'doctor_id': doctorId,
      'patient_id': patientId,
      'patient_name': patientName,
      'appointment_id': appointmentId,
      'visit_id': visitId,
      'service_date': serviceDate,
      'token_number': tokenNumber,
      'status': status,
      'priority': priority,
      'notes': notes,
      'issued_at': issuedAt,
      'called_at': calledAt,
      'served_at': servedAt,
      'completed_at': completedAt,
      'position': position,
      'estimated_wait_minutes': estimatedWaitMinutes,
    };
  }

  factory QueueToken.fromMap(Map<String, dynamic> map) {
    double? d(dynamic v) => (v as num?)?.toDouble();
    int? i(dynamic v) => (v as num?)?.toInt();
    return QueueToken(
      id: map['id']?.toString(),
      clinicId: map['clinic_id']?.toString(),
      doctorId: map['doctor_id']?.toString(),
      patientId: map['patient_id']?.toString(),
      patientName: map['patient_name']?.toString(),
      appointmentId: map['appointment_id']?.toString(),
      visitId: map['visit_id']?.toString(),
      serviceDate: map['service_date']?.toString() ?? '',
      tokenNumber: i(map['token_number']) ?? 0,
      status: map['status']?.toString() ?? 'waiting',
      priority: map['priority']?.toString() ?? 'normal',
      notes: map['notes']?.toString(),
      issuedAt: map['issued_at']?.toString(),
      calledAt: map['called_at']?.toString(),
      servedAt: map['served_at']?.toString(),
      completedAt: map['completed_at']?.toString(),
      position: i(map['position']),
      estimatedWaitMinutes: d(map['estimated_wait_minutes']),
    );
  }

  Map<String, dynamic> toJson() => toMap();
  factory QueueToken.fromJson(Map<String, dynamic> json) =>
      QueueToken.fromMap(json);
}

/// Live snapshot of a doctor's (or the general) queue: who's currently being
/// served/called, and who's coming up next.
class QueueNowServing {
  final String? doctorId;
  final String serviceDate;
  final QueueToken? current;
  final List<QueueToken> nextUp;

  const QueueNowServing({
    this.doctorId,
    required this.serviceDate,
    this.current,
    this.nextUp = const [],
  });

  factory QueueNowServing.fromMap(Map<String, dynamic> map) {
    final rawNext = map['next_up'] as List? ?? const [];
    return QueueNowServing(
      doctorId: map['doctor_id']?.toString(),
      serviceDate: map['service_date']?.toString() ?? '',
      current: map['current'] is Map
          ? QueueToken.fromMap(Map<String, dynamic>.from(map['current'] as Map))
          : null,
      nextUp: rawNext
          .whereType<Map>()
          .map((e) => QueueToken.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}
