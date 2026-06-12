import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/appointment_request.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_domain/models/reminder_template.dart';

class MockPatientRepository {
  String _activeClinicId = '00000000-0000-0000-0000-000000000000';
  String? _activePatientId;

  String get activeClinicId => _activeClinicId;
  String? get activePatientId => _activePatientId;

  void updateSessionContext({String? clinicId, String? patientId}) {
    if (clinicId != null && clinicId.isNotEmpty) {
      _activeClinicId = clinicId;
    }
    _activePatientId = patientId;
  }

  final List<AppointmentRequest> _appointmentRequests = [];
  final List<PatientVital> _loggedVitals = [];
  final List<Appointment> _appointments = [
    Appointment(
      id: '501',
      patientId: '101',
      appointmentDate: '2026-03-16',
      appointmentTime: '10:30',
      status: 'booked',
      reason: 'Diabetes follow-up',
      notes: 'Dr. Arjun Sen|General Medicine',
      sourceType: 'patient_app',
      syncStatus: 'local_only',
      createdByRole: 'patient',
      reviewStatus: 'accepted',
    ),
  ];

  final List<Doctor> _doctors = [
    Doctor(
      id: 'doc-1',
      clinicId: 'clinic-1',
      fullName: 'Dr. Nisha Kapoor',
      qualification: 'MBBS, MD (Cardiology)',
      specializationCode: 'cardiology',
      specializationLabel: 'Cardiology',
      registrationNumber: 'WBMC-45512',
      phone: '+91 9811111111',
      email: 'nisha.kapoor@pulsecare.local',
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
      displayName: 'Dr. Nisha Kapoor',
      professionalBio:
          'Specialist in preventive and interventional cardiology.',
      consultationModes: 'both',
      yearsOfExperience: 12,
      specialtyTags: '["Cardiology"]',
      discoverableFlag: 1,
      acceptingNewPatientsFlag: 1,
    ),
    Doctor(
      id: 'doc-2',
      clinicId: 'clinic-1',
      fullName: 'Dr. Arjun Sen',
      qualification: 'MBBS, DNB (Family Medicine)',
      specializationCode: 'general',
      specializationLabel: 'General Medicine',
      registrationNumber: 'WBMC-62340',
      phone: '+91 9822222222',
      email: 'arjun.sen@pulsecare.local',
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
      displayName: 'Dr. Arjun Sen',
      professionalBio:
          'Focused on chronic care and lifestyle disease management.',
      consultationModes: 'in_person',
      yearsOfExperience: 9,
      specialtyTags: '["General"]',
      discoverableFlag: 1,
      acceptingNewPatientsFlag: 1,
    ),
    Doctor(
      id: 'doc-3',
      clinicId: 'clinic-2',
      fullName: 'Dr. Ria Mukherjee',
      qualification: 'MBBS, MD (Pediatrics)',
      specializationCode: 'pediatrics',
      specializationLabel: 'Pediatrics',
      registrationNumber: 'WBMC-70119',
      phone: '+91 9833333333',
      email: 'ria.mukherjee@pulsecare.local',
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
      displayName: 'Dr. Ria Mukherjee',
      professionalBio:
          'Pediatric consultant with focus on preventive child health.',
      consultationModes: 'both',
      yearsOfExperience: 7,
      specialtyTags: '["Pediatrics"]',
      discoverableFlag: 1,
      acceptingNewPatientsFlag: 1,
    ),
  ];

  final List<Patient> _familyMembers = [];

  Future<List<Patient>> getFamilyMembers({String? patientId}) async {
    return List<Patient>.unmodifiable(_familyMembers);
  }

  Future<bool> addFamilyMember({
    required String name,
    required String phone,
    required String relationshipType,
  }) async {
    _familyMembers.add(
      Patient(
        patientId: 'family-${_familyMembers.length + 1}',
        name: name,
        age: 0,
        sex: '',
        phone: phone,
        address: '',
        createdAt: DateTime.now().toIso8601String(),
        profileSource: 'future_patient_app',
      ),
    );
    return true;
  }

  Future<Patient> getCurrentPatient() async {
    return getCurrentPatientProfile();
  }

  Future<Patient> getCurrentPatientProfile({String? patientId}) async {
    final resolvedId = patientId ?? _activePatientId;
    return Patient(
      patientId: resolvedId ?? '00000000-0000-0000-0000-000000000101',
      name: 'Aarav Mehta',
      age: 34,
      sex: 'Male',
      phone: '+91 9876543210',
      address: 'Salt Lake, Kolkata',
      createdAt: DateTime.now().toIso8601String(),
      bloodGroup: 'B+',
      preferredLanguage: 'en',
      emergencyContact: 'Neha Mehta',
      emergencyPhone: '+91 9876501234',
      addressLine: 'Flat 5B, Block AC-13',
      city: 'Kolkata',
      state: 'West Bengal',
      pincode: '700091',
      profileSource: 'future_patient_app',
    );
  }

  Future<Patient> getPatientProfile(String patientId) {
    return getCurrentPatientProfile(patientId: patientId);
  }

  Future<bool> updatePatientProfile(Map<String, dynamic> updates) async {
    return true;
  }

  Future<bool> linkAbhaId(String abhaId) async {
    return true;
  }

  Future<Map<String, bool>> getConsents(String patientId) async {
    return {
      'data_share': false,
      'push_notifications': true,
      'two_factor_auth': false,
    };
  }

  Future<bool> toggleConsent(String type, bool value) async {
    return true;
  }

  Future<bool> uploadRecord(String filePath, String reportType, String category, {String? visitId}) async {
    return true;
  }

  Future<bool> logVitalSign(PatientVital vital, {String? patientId}) async {
    _loggedVitals.add(vital);
    return true;
  }

  Future<Appointment?> getNextAppointment() async {
    if (_appointments.isEmpty) {
      return null;
    }

    _appointments.sort(_compareAppointments);
    return _appointments.first;
  }

  Future<List<ReminderTemplate>> getRecentReminders({String? patientId}) async {
    return const [
      ReminderTemplate(
        id: 'patient-rem-1',
        type: 'lab_test',
        titleEn: 'Fasting Blood Sugar',
        bodyEn: 'Fasting Blood Sugar test due tomorrow.',
      ),
      ReminderTemplate(
        id: 'patient-rem-2',
        type: 'medication',
        titleEn: 'Evening Medication',
        bodyEn: 'Take Metformin 500mg after dinner today.',
      ),
      ReminderTemplate(
        id: 'patient-rem-3',
        type: 'appointment',
        titleEn: 'Appointment Prep',
        bodyEn: 'Upload latest HbA1c report before your next visit.',
      ),
    ];
  }

  Future<List<Doctor>> getAvailableDoctors(String clinicId) async {
    return _doctors
        .where((doctor) => doctor.clinicId == clinicId)
        .toList(growable: false);
  }

  Future<List<Appointment>> getUpcomingAppointments({String? patientId}) async {
    final upcoming =
        _appointments
            .where(
              (appointment) =>
                  appointment.status.toLowerCase() != 'cancelled' &&
                  (patientId == null || appointment.patientId == patientId),
            )
            .toList()
          ..sort(_compareAppointments);
    return upcoming;
  }

  Future<List<String>> getAvailableSlots(String doctorId, DateTime date) async {
    final weekday = date.weekday;
    if (weekday == DateTime.sunday) {
      return ['10:00 AM', '10:30 AM', '11:00 AM'];
    }
    if (doctorId == 'doc-1') {
      return ['09:30 AM', '10:00 AM', '11:00 AM', '05:00 PM'];
    }
    if (doctorId == 'doc-2') {
      return ['10:00 AM', '10:30 AM', '11:00 AM', '04:30 PM'];
    }
    return ['11:30 AM', '12:00 PM', '05:00 PM', '05:30 PM'];
  }

  Future<bool> bookAppointment(
    String patientId,
    String clinicId,
    String doctorId,
    DateTime slot,
  ) async {
    final preferredDate =
        '${slot.year.toString().padLeft(4, '0')}-${slot.month.toString().padLeft(2, '0')}-${slot.day.toString().padLeft(2, '0')}';
    final preferredTimeRange =
        '${((slot.hour + 11) % 12 + 1).toString().padLeft(2, '0')}:${slot.minute.toString().padLeft(2, '0')} ${slot.hour >= 12 ? 'PM' : 'AM'}';

    _appointmentRequests.add(
      AppointmentRequest(
        patientId: patientId,
        requesterName: 'Patient User',
        requesterPhone: '+91 9876543210',
        preferredDate: preferredDate,
        preferredTimeRange: preferredTimeRange,
        reasonForVisit: 'General consultation',
        sourceType: 'patient_app',
        status: 'pending',
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      ),
    );

    final bookedAppointment = Appointment(
      id: (_appointments.length + 700).toString(),
      patientId: patientId,
      appointmentDate: preferredDate,
      appointmentTime: _slotTo24Hour(preferredTimeRange),
      status: 'booked',
      reason: 'General consultation',
      notes: 'Doctor #$doctorId|Clinic #$clinicId',
      sourceType: 'patient_app',
      syncStatus: 'local_only',
      createdByRole: 'patient',
      reviewStatus: 'pending',
    );

    _appointments.add(bookedAppointment);
    _appointments.sort(_compareAppointments);
    return true;
  }

  Future<List<Appointment>> getPastAppointments({String? patientId}) async {
    final past = [
      Appointment(
        id: '301',
        patientId: patientId ?? '101',
        appointmentDate: '2026-02-14',
        appointmentTime: '09:45',
        status: 'completed',
        reason: 'Routine heart health review',
        notes: 'Dr. Nisha Kapoor|Cardiology',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
        reviewStatus: 'accepted',
      ),
      Appointment(
        id: '302',
        patientId: patientId ?? '101',
        appointmentDate: '2026-01-22',
        appointmentTime: '11:15',
        status: 'completed',
        reason: 'Seasonal allergy consultation',
        notes: 'Dr. Arjun Sen|General Medicine',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
        reviewStatus: 'accepted',
      ),
      Appointment(
        id: '303',
        patientId: patientId ?? '101',
        appointmentDate: '2025-12-10',
        appointmentTime: '17:00',
        status: 'completed',
        reason: 'Child vaccination guidance',
        notes: 'Dr. Ria Mukherjee|Pediatrics',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
        reviewStatus: 'accepted',
      ),
    ];
    return past;
  }

  Future<bool> cancelAppointment(String appointmentId) async {
    final index = _appointments.indexWhere(
      (appointment) => appointment.id == appointmentId,
    );
    if (index < 0) {
      return false;
    }

    _appointments[index].status = 'cancelled';
    return true;
  }

  Future<List<Report>> getPatientRecords({String? patientId}) async {
    final resolvedPatientId = patientId ?? '101';
    return [
      Report(
        reportId: '901',
        patientId: resolvedPatientId,
        filePath: '/records/blood_test_feb_2026.pdf',
        reportType: 'Blood Test',
        date: '2026-02-15',
        category: 'lab_report',
        notes: 'Lipid profile and fasting blood sugar',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
      ),
      Report(
        reportId: '902',
        patientId: resolvedPatientId,
        filePath: '/records/prescription_jan_2026.pdf',
        reportType: 'Previous Prescription',
        date: '2026-01-22',
        category: 'prescription_copy',
        notes: 'Cardiology follow-up medicines',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
      ),
      Report(
        reportId: '903',
        patientId: resolvedPatientId,
        filePath: '/records/chest_scan_dec_2025.jpg',
        reportType: 'Chest Scan',
        date: '2025-12-12',
        category: 'xray',
        notes: 'Chest scan image from annual screening',
        sourceType: 'patient_app',
        syncStatus: 'local_only',
        createdByRole: 'patient',
      ),
    ];
  }

  Future<List<Report>> getPatientVisits(String patientId) async {
    return [
      Report(
        reportId: 'visit-901',
        patientId: patientId,
        visitId: 'visit-901',
        filePath: '',
        reportType: 'Visit Summary',
        date: '2026-02-15',
        category: 'other',
        notes:
            'Take medicine after meals • Avoid sugary food • Walk 30 min daily',
        sourceType: 'patient_app',
        sourceReferenceId: 'visit-901',
        syncStatus: 'local_only',
        createdByRole: 'doctor',
        reviewStatus: 'accepted',
      ),
    ];
  }

  int _compareAppointments(Appointment a, Appointment b) {
    final aDateTime =
        DateTime.tryParse('${a.appointmentDate}T${a.appointmentTime}') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final bDateTime =
        DateTime.tryParse('${b.appointmentDate}T${b.appointmentTime}') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return aDateTime.compareTo(bDateTime);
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
}
