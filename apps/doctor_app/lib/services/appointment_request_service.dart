import 'dart:math';
import 'package:clinic_domain/models/appointment_request.dart';
import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';

class AppointmentRequestService {
  static final AppointmentRequestService instance =
      AppointmentRequestService._init();
  AppointmentRequestService._init();

  /// Approve a request: create a confirmed Appointment, link it, update status, log audit
  Future<void> approveRequest(
    AppointmentRequest req,
    String patientId,
    String appointmentTime,
  ) async {
    final now = DateTime.now().toIso8601String();

    // Create a confirmed appointment
    final appointment = Appointment(
      patientId: patientId,
      appointmentDate: req.preferredDate,
      appointmentTime: appointmentTime,
      status: 'booked',
      reason: req.reasonForVisit,
      notes: req.notes,
      sourceType: 'patient_app',
    );
    final appointmentId = await DatabaseHelper.instance.insertAppointment(
      appointment,
    );

    // Update the request
    req.status = 'approved';
    req.linkedAppointmentId = appointmentId.toString();
    req.patientId = patientId;
    req.updatedAt = now;
    await DatabaseHelper.instance.updateAppointmentRequest(req);

    // Audit
    await AuditService.logAction(
      entityType: 'appointment_request',
      entityId: req.id ?? '0',
      action: 'approve',
      summary:
          'Approved request from ${req.requesterName}. Created appointment #$appointmentId.',
    );
  }

  /// Reject a request with a reason
  Future<void> rejectRequest(AppointmentRequest req, String reason) async {
    req.status = 'rejected';
    req.notes = (req.notes != null
        ? '${req.notes}\nRejection: $reason'
        : 'Rejection: $reason');
    req.updatedAt = DateTime.now().toIso8601String();
    await DatabaseHelper.instance.updateAppointmentRequest(req);

    await AuditService.logAction(
      entityType: 'appointment_request',
      entityId: req.id ?? '0',
      action: 'reject',
      summary: 'Rejected request from ${req.requesterName}. Reason: $reason',
    );
  }

  /// Propose a new slot (counter-offer)
  Future<void> proposeNewSlot(
    AppointmentRequest req,
    String newDate,
    String newTimeRange,
  ) async {
    req.status = 'reschedule_proposed';
    req.proposedNewSlot = '$newDate $newTimeRange';
    req.updatedAt = DateTime.now().toIso8601String();
    await DatabaseHelper.instance.updateAppointmentRequest(req);

    await AuditService.logAction(
      entityType: 'appointment_request',
      entityId: req.id ?? '0',
      action: 'reschedule_proposed',
      summary:
          'Proposed new slot $newDate $newTimeRange for ${req.requesterName}.',
    );
  }

  /// Generate a realistic fake appointment request for testing
  Future<AppointmentRequest> simulateIncomingRequest() async {
    final random = Random();
    final names = [
      'Arun Kumar',
      'Priya Sharma',
      'Ravi Patel',
      'Meena Devi',
      'Suresh Gupta',
      'Anita Roy',
      'Vikram Singh',
      'Lakshmi Nair',
      'Rajesh Mehta',
      'Sunita Joshi',
    ];
    final reasons = [
      'General checkup',
      'Fever and cold',
      'Follow-up visit',
      'Skin rash',
      'Headache',
      'Back pain',
      'Blood test results',
      'Joint pain',
      'Breathing difficulty',
      'Eye irritation',
    ];
    final specialties = [
      'General Medicine',
      'Dermatology',
      'Orthopedics',
      'ENT',
      'Cardiology',
      'Pediatrics',
    ];

    final now = DateTime.now();
    final futureDate = now.add(Duration(days: random.nextInt(7) + 1));
    final dateStr =
        "${futureDate.year}-${futureDate.month.toString().padLeft(2, '0')}-${futureDate.day.toString().padLeft(2, '0')}";

    final startHour = 9 + random.nextInt(7); // 9-15
    final timeRange =
        "${startHour.toString().padLeft(2, '0')}:00-${(startHour + 1).toString().padLeft(2, '0')}:00";

    final request = AppointmentRequest(
      requesterName: names[random.nextInt(names.length)],
      requesterPhone: '9${random.nextInt(900000000) + 100000000}',
      preferredDate: dateStr,
      preferredTimeRange: timeRange,
      specialty: specialties[random.nextInt(specialties.length)],
      reasonForVisit: reasons[random.nextInt(reasons.length)],
      sourceType: 'simulated',
      status: 'pending',
      createdAt: now.toIso8601String(),
      updatedAt: now.toIso8601String(),
    );

    final id = await DatabaseHelper.instance.insertAppointmentRequest(request);
    request.id = id.toString();

    await AuditService.logAction(
      entityType: 'appointment_request',
      entityId: id.toString(),
      action: 'simulate',
      summary: 'Simulated incoming request from ${request.requesterName}.',
    );

    return request;
  }

  /// Expire old pending requests (older than 48 hours)
  Future<int> expireOldRequests() async {
    final cutoff = DateTime.now()
        .subtract(const Duration(hours: 48))
        .toIso8601String();
    final pending = await DatabaseHelper.instance
        .getAppointmentRequestsByStatus('pending');
    int expired = 0;

    for (final req in pending) {
      if (req.createdAt.compareTo(cutoff) < 0) {
        req.status = 'expired';
        req.updatedAt = DateTime.now().toIso8601String();
        await DatabaseHelper.instance.updateAppointmentRequest(req);
        expired++;
      }
    }
    return expired;
  }
}
