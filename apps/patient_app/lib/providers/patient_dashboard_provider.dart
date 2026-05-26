import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/appointment_request.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_domain/models/reminder_template.dart';
import 'package:flutter/foundation.dart';

import 'patient_auth_provider.dart';
import '../services/mock_patient_repository.dart';

class PatientDashboardProvider extends ChangeNotifier {
  PatientDashboardProvider({
    required MockPatientRepository repository,
    required PatientAuthProvider authProvider,
  }) : _repository = repository,
       _authProvider = authProvider;

  final MockPatientRepository _repository;
  final PatientAuthProvider _authProvider;

  bool _isLoading = false;
  bool _isBooking = false;
  bool _isCancellingAppointment = false;
  bool _isLoggingVitals = false;
  Patient? _patient;
  List<PatientVital> _loggedVitals = [];
  List<Appointment> _upcomingAppointments = [];
  List<Appointment> _pastAppointments = [];
  List<Report> _records = [];
  List<Doctor> _doctors = [];
  List<ReminderTemplate> _reminders = [];
  String? _bookingError;
  Map<String, bool> _consents = {};

  bool get isLoading => _isLoading;
  bool get isBooking => _isBooking;
  bool get isCancellingAppointment => _isCancellingAppointment;
  bool get isLoggingVitals => _isLoggingVitals;
  Patient? get patient => _patient;
  List<PatientVital> get loggedVitals => _loggedVitals;
  Appointment? get nextAppointment =>
      _upcomingAppointments.isEmpty ? null : _upcomingAppointments.first;
  List<Appointment> get upcomingAppointments => _upcomingAppointments;
  List<Appointment> get pastAppointments => _pastAppointments;
  List<Report> get records => _records;
  List<Doctor> get doctors => _doctors;
  List<ReminderTemplate> get reminders => _reminders;
  String? get bookingError => _bookingError;

  Future<void> loadDashboard() async {
    final patientId = _authProvider.currentPatientId;
    if (patientId == null || patientId.isEmpty) {
      clearSession(notify: false);
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();

    final patientFuture = _repository.getPatientProfile(patientId);
    final upcomingAppointmentsFuture = _repository.getUpcomingAppointments(
      patientId: patientId,
    );
    final pastAppointmentsFuture = _repository.getPastAppointments(
      patientId: patientId,
    );
    final recordsFuture = _loadRecordsForPatient(patientId);
    final remindersFuture = _repository.getRecentReminders(
      patientId: patientId,
    );
    final doctorsFuture = _repository.getAvailableDoctors(
      _repository.activeClinicId,
    );
    final consentsFuture = _repository.getConsents(patientId);

    _patient = await patientFuture;
    _upcomingAppointments = await upcomingAppointmentsFuture;
    _pastAppointments = await pastAppointmentsFuture;
    _records = await recordsFuture;
    _reminders = await remindersFuture;
    _doctors = await doctorsFuture;
    _consents = await consentsFuture;

    _isLoading = false;
    notifyListeners();
  }

  Future<void> loadAvailableDoctors() async {
    _doctors = await _repository.getAvailableDoctors(_repository.activeClinicId);
    notifyListeners();
  }

  Future<void> loadPatientProfile() async {
    final patientId = _authProvider.currentPatientId;
    if (patientId == null || patientId.isEmpty) {
      clearSession();
      return;
    }
    _patient = await _repository.getPatientProfile(patientId);
    notifyListeners();
  }

  Future<List<String>> getAvailableSlots(String doctorId, DateTime date) {
    return _repository.getAvailableSlots(doctorId, date);
  }

  Future<void> loadAppointments() async {
    final patientId = _authProvider.currentPatientId;
    if (patientId == null || patientId.isEmpty) {
      clearSession();
      return;
    }
    _upcomingAppointments = await _repository.getUpcomingAppointments(
      patientId: patientId,
    );
    _pastAppointments = await _repository.getPastAppointments(
      patientId: patientId,
    );
    notifyListeners();
  }

  Future<void> loadRecords() async {
    final patientId = _authProvider.currentPatientId;
    if (patientId == null || patientId.isEmpty) {
      clearSession();
      return;
    }
    _records = await _loadRecordsForPatient(patientId);
    notifyListeners();
  }

  Future<bool> updateProfile(Map<String, dynamic> updates) async {
    final success = await _repository.updatePatientProfile(updates);
    if (success) {
      await loadPatientProfile();
    }
    return success;
  }

  Future<bool> linkAbha(String abhaId) async {
    final success = await _repository.linkAbhaId(abhaId);
    if (success) {
      await loadPatientProfile();
    }
    return success;
  }

  bool getConsentStatus(String type) {
    return _consents[type] ?? false;
  }

  Future<bool> toggleConsent(String type, bool value) async {
    final success = await _repository.toggleConsent(type, value);
    if (success) {
      _consents[type] = value;
      notifyListeners();
    }
    return success;
  }

  Future<bool> uploadRecord(String filePath, String reportType, String category) async {
    final success = await _repository.uploadRecord(filePath, reportType, category);
    if (success) {
      await loadRecords();
    }
    return success;
  }

  Future<bool> submitBooking({
    required Doctor doctor,
    required DateTime date,
    required String slot,
    required String reasonForVisit,
    String? clinicId,
    String? doctorId,
  }) async {
    _isBooking = true;
    _bookingError = null;
    notifyListeners();

    try {
      final selectedPatient = _patient;
      if (selectedPatient == null) {
        _bookingError =
            'Unable to book right now. Please refresh and try again.';
        return false;
      }

      final request = AppointmentRequest(
        patientId: selectedPatient.patientId,
        requesterName: selectedPatient.name,
        requesterPhone: selectedPatient.phone,
        preferredDate: _formatDate(date),
        preferredTimeRange: slot,
        specialty: doctor.specializationLabel,
        reasonForVisit: reasonForVisit.trim().isEmpty
            ? 'General consultation'
            : reasonForVisit.trim(),
        sourceType: 'patient_app',
        status: 'pending',
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final patientId =
          selectedPatient.patientId ?? _authProvider.currentPatientId ?? '';
      final resolvedClinicId = clinicId ?? doctor.clinicId;
      final resolvedDoctorId = doctorId ?? doctor.id;
      if (patientId.isEmpty ||
          resolvedClinicId.isEmpty ||
          resolvedDoctorId.isEmpty) {
        _bookingError =
            'Unable to confirm booking due to missing patient or doctor details.';
        return false;
      }

      final slotDateTime = _slotDateTime(date, slot);
      final success = await _repository.bookAppointment(
        patientId,
        resolvedClinicId,
        resolvedDoctorId,
        slotDateTime,
      );
      if (!success) {
        _bookingError = 'Booking failed. Please try again.';
        return false;
      }

      final bookedAppointment = Appointment(
        patientId:
            selectedPatient.patientId ?? _authProvider.currentPatientId ?? '',
        appointmentDate: _formatDate(date),
        appointmentTime: _slotTo24Hour(slot),
        status: 'booked',
        reason: request.reasonForVisit,
        notes: '${doctor.displayName} • ${doctor.specializationLabel}',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
        reviewStatus: 'pending',
      );

      _upcomingAppointments = <Appointment>[
        bookedAppointment,
        ..._upcomingAppointments,
      ]..sort(_compareAppointments);
      return true;
    } finally {
      _isBooking = false;
      notifyListeners();
    }
  }

  Future<bool> cancelAppointment(Appointment appointment) async {
    final appointmentId = appointment.id;
    if (appointmentId == null) {
      return false;
    }

    _isCancellingAppointment = true;
    notifyListeners();

    try {
      final cancelled = await _repository.cancelAppointment(
        appointmentId,
      );
      if (!cancelled) {
        return false;
      }

      _upcomingAppointments = _upcomingAppointments
          .where((item) => item.id != appointmentId)
          .toList();

      final cancelledAppointment = Appointment(
        id: appointment.id,
        patientId: appointment.patientId,
        appointmentDate: appointment.appointmentDate,
        appointmentTime: appointment.appointmentTime,
        status: 'cancelled',
        reason: appointment.reason,
        notes: appointment.notes,
        followUpFromVisitId: appointment.followUpFromVisitId,
        sourceType: appointment.sourceType,
        sourceReferenceId: appointment.sourceReferenceId,
        syncStatus: appointment.syncStatus,
        createdByRole: appointment.createdByRole,
        lastReviewedAt: appointment.lastReviewedAt,
        reviewStatus: appointment.reviewStatus,
      );

      _pastAppointments = <Appointment>[
        cancelledAppointment,
        ..._pastAppointments,
      ]..sort((a, b) => _compareAppointments(b, a));
      return true;
    } finally {
      _isCancellingAppointment = false;
      notifyListeners();
    }
  }

  Future<bool> logVitalSign(PatientVital vital) async {
    final patientId = _authProvider.currentPatientId;
    if (patientId == null || patientId.isEmpty) {
      return false;
    }

    vital.patientId = patientId;
    _isLoggingVitals = true;
    notifyListeners();

    try {
      final saved = await _repository.logVitalSign(vital, patientId: patientId);
      if (!saved) {
        return false;
      }
      _loggedVitals = <PatientVital>[vital, ..._loggedVitals];
      return true;
    } finally {
      _isLoggingVitals = false;
      notifyListeners();
    }
  }

  void clearSession({bool notify = true}) {
    _isLoading = false;
    _isBooking = false;
    _isCancellingAppointment = false;
    _isLoggingVitals = false;
    _patient = null;
    _loggedVitals = [];
    _upcomingAppointments = [];
    _pastAppointments = [];
    _records = [];
    _reminders = [];
    _bookingError = null;
    if (notify) {
      notifyListeners();
    }
  }

  int _compareAppointments(Appointment a, Appointment b) {
    final aDateTime = _appointmentDateTime(a);
    final bDateTime = _appointmentDateTime(b);
    return aDateTime.compareTo(bDateTime);
  }

  DateTime _appointmentDateTime(Appointment appointment) {
    final full =
        '${appointment.appointmentDate}T${appointment.appointmentTime}';
    return DateTime.tryParse(full) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  String _slotTo24Hour(String slot) {
    final parts = slot.trim().split(' ');
    if (parts.length != 2) {
      return slot;
    }

    final timeParts = parts[0].split(':');
    if (timeParts.length != 2) {
      return slot;
    }

    var hour = int.tryParse(timeParts[0]);
    final minute = int.tryParse(timeParts[1]);
    final period = parts[1].toUpperCase();
    if (hour == null || minute == null) {
      return slot;
    }

    if (period == 'PM' && hour != 12) {
      hour += 12;
    } else if (period == 'AM' && hour == 12) {
      hour = 0;
    }

    final formattedHour = hour.toString().padLeft(2, '0');
    final formattedMinute = minute.toString().padLeft(2, '0');
    return '$formattedHour:$formattedMinute';
  }

  DateTime _slotDateTime(DateTime date, String slot) {
    final slot24h = _slotTo24Hour(slot);
    final parts = slot24h.split(':');
    if (parts.length != 2) {
      return DateTime(date.year, date.month, date.day, 9, 0);
    }

    final hour = int.tryParse(parts[0]) ?? 9;
    final minute = int.tryParse(parts[1]) ?? 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  Future<List<Report>> _loadRecordsForPatient(String patientId) async {
    final records = await _repository.getPatientRecords(patientId: patientId);
    final visits = await _repository.getPatientVisits(patientId);
    final merged = <Report>[...records, ...visits];
    merged.sort((a, b) => b.date.compareTo(a.date));
    return merged;
  }
}
