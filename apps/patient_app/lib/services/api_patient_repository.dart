import 'dart:convert';

import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/appointment_request.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/reminder_template.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';
import 'mock_patient_repository.dart';

class ApiPatientRepository extends MockPatientRepository {
  ApiPatientRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  static const String _fallbackClinicId =
      '00000000-0000-0000-0000-000000000000';
  static const String _fallbackPatientId =
      '00000000-0000-0000-0000-000000000000';
  static const String _fallbackStaffId = '00000000-0000-0000-0000-000000000000';

  String _activeClinicId = _fallbackClinicId;
  String _activePatientId = _fallbackPatientId;

  @override
  String get activeClinicId => _activeClinicId;

  @override
  String? get activePatientId =>
      _activePatientId == _fallbackPatientId ? null : _activePatientId;

  @override
  void updateSessionContext({String? clinicId, String? patientId}) {
    if (clinicId != null && clinicId.isNotEmpty) {
      _activeClinicId = clinicId;
    }
    if (patientId != null && patientId.isNotEmpty) {
      _activePatientId = patientId;
    }
  }

  final List<AppointmentRequest> _appointmentRequests = [];
  final List<PatientVital> _loggedVitals = [];
  final List<Appointment> _appointments = [
    Appointment(
      id: '501',
      patientId: '00000000-0000-0000-0000-000000000101',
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

  @override
  Future<Patient> getCurrentPatient() async {
    return getCurrentPatientProfile();
  }

  @override
  Future<Patient?> loginWithPhone(String phone) async {
    final requested = await requestOtp(phone);
    if (!requested) {
      return null;
    }
    return verifyOtp(phone: phone, otp: '123456');
  }

  @override
  Future<bool> requestOtp(String phone) async {
    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/auth/patient/request-otp',
    );

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'phone': phone.trim()}),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: patient/request-otp failed - ${response.statusCode} ${response.body}',
        );
        return false;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final clinicId = _toId(decoded['clinic_id'], fallback: _activeClinicId);
        _activeClinicId = clinicId;
      }
      AppLogger.i('API Success: patient/request-otp completed');
      return true;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/request-otp request failed',
        error,
        stackTrace,
      );
      return false;
    }
  }

  @override
  Future<Patient?> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/auth/patient/verify-otp',
    );

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'phone': phone.trim(),
          'otp': otp.trim(),
          'clinic_id': _activeClinicId,
        }),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: patient/verify-otp failed - ${response.statusCode} ${response.body}',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        AppLogger.e('API Error: patient/verify-otp returned invalid JSON');
        return null;
      }

      final patient = _toPatient(decoded);
      _activeClinicId = _toId(decoded['clinic_id'], fallback: _activeClinicId);
      _activePatientId = patient.patientId ?? _fallbackPatientId;
      AppLogger.i('API Success: patient/verify-otp completed');
      return patient;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: patient/verify-otp request failed',
        error,
        stackTrace,
      );
      return null;
    }
  }

  @override
  Future<Patient> getCurrentPatientProfile({String? patientId}) async {
    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/patients/me').replace(
      queryParameters: <String, String>{
        'clinic_id': _activeClinicId,
        // ignore: use_null_aware_elements
        if (patientId case final resolvedPatientId?)
          'patient_id': resolvedPatientId,
      },
    );

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _fallbackPatient();
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return _fallbackPatient();
      }

      return _toPatient(decoded);
    } catch (_) {
      return _fallbackPatient();
    }
  }

  @override
  Future<List<Doctor>> getAvailableDoctors() async {
    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/doctors',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <Doctor>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const <Doctor>[];
      }

      return decoded
          .whereType<Map<String, dynamic>>()
          .map(_toDoctor)
          .toList(growable: false);
    } catch (_) {
      return const <Doctor>[];
    }
  }

  @override
  Future<List<Appointment>> getPastAppointments({String? patientId}) async {
    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/appointments').replace(
      queryParameters: <String, String>{
        'clinic_id': _activeClinicId,
        // ignore: use_null_aware_elements
        if (patientId case final resolvedPatientId?)
          'patient_id': resolvedPatientId,
      },
    );

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <Appointment>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const <Appointment>[];
      }

      final appointments =
          decoded
              .whereType<Map<String, dynamic>>()
              .map(_toAppointment)
              .toList(growable: false)
            ..sort((a, b) => _compareAppointments(b, a));

      return appointments;
    } catch (_) {
      return const <Appointment>[];
    }
  }

  @override
  Future<bool> bookAppointment(AppointmentRequest request) async {
    _appointmentRequests.add(request);

    final doctors = await getAvailableDoctors();
    final matchedDoctor = doctors.where((doctor) {
      return doctor.specializationLabel.toLowerCase() ==
          (request.specialty ?? '').toLowerCase();
    }).toList();

    final doctorId = matchedDoctor.isNotEmpty
        ? matchedDoctor.first.id
        : (doctors.isNotEmpty ? doctors.first.id : _fallbackStaffId);

    final payload = <String, dynamic>{
      'clinic_id': _activeClinicId,
      'patient_id': request.patientId ?? _activePatientId,
      'doctor_id': doctorId,
      'appointment_date': request.preferredDate,
      'appointment_time': _slotTo24Hour(request.preferredTimeRange),
      'status': 'booked',
      'reason': request.reasonForVisit ?? 'General consultation',
    };

    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/appointments');

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> logVitalSign(PatientVital vital, {String? patientId}) async {
    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/vitals');
    final resolvedPatientId = patientId ?? vital.patientId;

    final payload = <String, dynamic>{
      'clinic_id': _activeClinicId,
      'patient_id': resolvedPatientId,
      'recorded_by': _fallbackStaffId,
      'systolic_bp': vital.vitalType == 'blood_pressure'
          ? vital.value.round()
          : null,
      'diastolic_bp': vital.vitalType == 'blood_pressure'
          ? (vital.value2?.round())
          : null,
      'blood_glucose': vital.vitalType == 'blood_glucose' ? vital.value : null,
      'body_weight': vital.vitalType == 'weight' ? vital.value : null,
      'recorded_at': vital.recordedAt,
    };

    try {
      final response = await _client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      final success = response.statusCode >= 200 && response.statusCode < 300;
      if (success) {
        _loggedVitals.add(vital);
      }
      return success;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Appointment?> getNextAppointment() async {
    if (_appointments.isEmpty) {
      return null;
    }

    _appointments.sort(_compareAppointments);
    return _appointments.first;
  }

  @override
  Future<List<ReminderTemplate>> getRecentReminders({String? patientId}) async {
    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/reminders').replace(
      queryParameters: <String, String>{
        'clinic_id': _activeClinicId,
        'patient_id': patientId ?? _activePatientId,
      },
    );

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <ReminderTemplate>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const <ReminderTemplate>[];
      }

      final reminders = <ReminderTemplate>[];
      for (final item in decoded) {
        if (item is! Map) {
          continue;
        }

        final map = Map<String, dynamic>.from(item);
        reminders.add(_toReminderTemplate(map));
      }

      return reminders;
    } catch (_) {
      return const <ReminderTemplate>[];
    }
  }

  @override
  Future<List<Appointment>> getUpcomingAppointments({String? patientId}) async {
    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/appointments').replace(
      queryParameters: <String, String>{
        'clinic_id': _activeClinicId,
        // ignore: use_null_aware_elements
        if (patientId case final resolvedPatientId?)
          'patient_id': resolvedPatientId,
      },
    );

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <Appointment>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const <Appointment>[];
      }

      final upcoming =
          decoded
              .whereType<Map<String, dynamic>>()
              .map(_toAppointment)
              .where((appointment) {
                final status = appointment.status.toLowerCase();
                return status != 'cancelled' &&
                    status != 'completed' &&
                    (patientId == null || appointment.patientId == patientId);
              })
              .toList(growable: false)
            ..sort(_compareAppointments);

      return upcoming;
    } catch (_) {
      return const <Appointment>[];
    }
  }

  @override
  Future<List<String>> getAvailableSlots(String doctorId, DateTime date) async {
    final uri =
        Uri.parse(
          '${ApiConfig.getBaseUrl()}/v1/doctors/$doctorId/slots',
        ).replace(
          queryParameters: {
            'date': _formatDate(date),
            'clinic_id': _activeClinicId,
          },
        );

    try {
      final response = await _client.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <String>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const <String>[];
      }

      final slots = decoded['time_slots'];
      if (slots is! List) {
        return const <String>[];
      }

      return slots
          .map((slot) => _toString(slot))
          .where((slot) => slot.isNotEmpty)
          .toList();
    } catch (_) {
      return const <String>[];
    }
  }

  @override
  Future<bool> cancelAppointment(String appointmentId) async {
    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/appointments/$appointmentId/cancel',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final response = await _client.patch(uri);
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Report>> getPatientRecords({String? patientId}) async {
    if (patientId == null) {
      return const <Report>[];
    }

    final recordsUri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/records')
        .replace(
          queryParameters: {
            'clinic_id': _activeClinicId,
            'patient_id': patientId,
          },
        );
    final visitsUri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$patientId/visits',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final recordsResponse = await _client.get(recordsUri);
      final visitsResponse = await _client.get(visitsUri);

      final timeline = <Report>[];

      if (recordsResponse.statusCode >= 200 &&
          recordsResponse.statusCode < 300) {
        final decodedRecords = jsonDecode(recordsResponse.body);
        if (decodedRecords is List) {
          for (final item in decodedRecords) {
            if (item is! Map) {
              continue;
            }

            final map = Map<String, dynamic>.from(item);
            timeline.add(_toReport(map));
          }
        }
      }

      if (visitsResponse.statusCode >= 200 && visitsResponse.statusCode < 300) {
        final decodedVisits = jsonDecode(visitsResponse.body);
        if (decodedVisits is List) {
          for (final item in decodedVisits) {
            if (item is! Map) {
              continue;
            }

            final visitMap = Map<String, dynamic>.from(item);
            timeline.addAll(_toVisitReports(visitMap));
          }
        }
      }

      timeline.sort((a, b) => b.date.compareTo(a.date));
      return timeline;
    } catch (_) {
      return const <Report>[];
    }
  }

  Report _toReport(Map<String, dynamic> map) {
    final rawCategory = _toString(map['record_type'], fallback: 'other');
    final normalizedCategory = Report.categories.contains(rawCategory)
        ? rawCategory
        : 'other';

    return Report(
      reportId: _toId(map['id']),
      patientId: _toId(map['patient_id'], fallback: _activePatientId),
      filePath: _toString(map['file_url']),
      reportType: _toString(map['title'], fallback: 'Medical Record'),
      date: _toString(map['upload_date'], fallback: ''),
      category: normalizedCategory,
      notes: _toString(map['title']),
      sourceType: 'patient_app',
      syncStatus: 'synced_future',
      createdByRole: 'patient',
      reviewStatus: 'accepted',
    );
  }

  List<Report> _toVisitReports(Map<String, dynamic> visitMap) {
    final visitId = _toId(visitMap['id']);
    final patientId = _toId(visitMap['patient_id'], fallback: _activePatientId);
    final visitDate = _toString(visitMap['visit_date']);
    final diagnosis = _toString(
      visitMap['diagnosis'],
      fallback: 'Visit Summary',
    );
    final symptoms = _toString(visitMap['chief_complaint']);
    final advice = _toString(visitMap['advice']);

    final reports = <Report>[
      Report(
        reportId: visitId,
        patientId: patientId,
        visitId: visitId,
        filePath: '',
        reportType: diagnosis,
        date: visitDate,
        category: 'other',
        notes: [symptoms, advice].where((item) => item.isNotEmpty).join(' • '),
        sourceType: 'patient_app',
        sourceReferenceId: visitId.toString(),
        syncStatus: 'synced_future',
        createdByRole: 'doctor',
        reviewStatus: 'accepted',
      ),
    ];

    final rawPrescriptions = visitMap['prescriptions'];
    if (rawPrescriptions is List) {
      for (final raw in rawPrescriptions) {
        if (raw is! Map) {
          continue;
        }

        final prescription = Map<String, dynamic>.from(raw);
        final medicineName = _toString(
          prescription['medicine_name'],
          fallback: 'Prescription',
        );
        final dosage = _toString(prescription['dosage']);
        final frequency = _toString(prescription['frequency']);
        final duration = _toString(prescription['duration']);
        final instructions = _toString(prescription['instructions']);

        reports.add(
          Report(
            reportId: _toId(prescription['id']),
            patientId: patientId,
            visitId: visitId,
            filePath: '',
            reportType: medicineName,
            date: visitDate,
            category: 'prescription_copy',
            notes: [
              dosage,
              frequency,
              duration,
              instructions,
            ].where((item) => item.isNotEmpty).join(' • '),
            sourceType: 'patient_app',
            sourceReferenceId: _toString(prescription['id']),
            syncStatus: 'synced_future',
            createdByRole: 'doctor',
            reviewStatus: 'accepted',
          ),
        );
      }
    }

    return reports;
  }

  ReminderTemplate _toReminderTemplate(Map<String, dynamic> map) {
    final title = _toString(map['title'], fallback: 'Reminder');
    final description = _toString(map['description']);
    final dueDate = _toString(map['due_date']);
    final body = dueDate.isEmpty ? description : '$description\nDue: $dueDate';

    return ReminderTemplate(
      id: _toString(
        map['id'],
        fallback: DateTime.now().millisecondsSinceEpoch.toString(),
      ),
      type: 'general',
      titleEn: title,
      bodyEn: body,
    );
  }

  Doctor _toDoctor(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    final idValue = map['id'];
    final id = idValue?.toString() ?? '0';
    final specialty = _toString(map['specialty'], fallback: 'General Medicine');

    return Doctor(
      id: id,
      clinicId: _toId(map['clinic_id'], fallback: _activeClinicId),
      fullName: _toString(map['name'], fallback: 'Unknown Doctor'),
      qualification: _toString(map['qualification']),
      specializationCode: specialty.toLowerCase().replaceAll(' ', '_'),
      specializationLabel: specialty,
      registrationNumber: 'REG-$id',
      phone: null,
      email: null,
      createdAt: now,
      updatedAt: now,
      displayName: _toString(map['name'], fallback: 'Unknown Doctor'),
      professionalBio: '',
      consultationModes: 'both',
      yearsOfExperience: _toInt(map['experience_years']),
      specialtyTags: '["$specialty"]',
      discoverableFlag: 1,
      acceptingNewPatientsFlag: 1,
    );
  }

  Patient _toPatient(Map<String, dynamic> map) {
    final clinicId = _toId(map['clinic_id'], fallback: _activeClinicId);
    _activeClinicId = clinicId;
    return Patient(
      patientId: _toId(map['id']),
      name: _toString(map['name'], fallback: 'Patient'),
      age: _toInt(map['age'], fallback: 0),
      sex: _toString(map['sex']),
      phone: _toString(map['phone']),
      address: _toString(map['address']),
      createdAt: _toString(
        map['created_at'],
        fallback: DateTime.now().toIso8601String(),
      ),
      bloodGroup: _toStringOrNull(map['blood_group']),
      allergies: _toString(map['allergies']),
      emergencyContact: _toStringOrNull(map['emergency_contact']),
      emergencyPhone: _toStringOrNull(map['emergency_phone']),
      addressLine: _toStringOrNull(map['address_line']),
      city: _toStringOrNull(map['city']),
      state: _toStringOrNull(map['state']),
      pincode: _toStringOrNull(map['pincode']),
      profileSource: 'future_patient_app',
    );
  }

  Appointment _toAppointment(Map<String, dynamic> map) {
    final doctorId = _toId(map['doctor_id']);

    return Appointment(
      id: _toId(map['id']),
      patientId: _toId(map['patient_id'], fallback: _activePatientId),
      appointmentDate: _toString(map['appointment_date'], fallback: ''),
      appointmentTime: _toString(map['appointment_time'], fallback: ''),
      status: _toString(map['status'], fallback: 'booked'),
      reason: _toStringOrNull(map['reason']),
      notes: doctorId.isNotEmpty
          ? 'Doctor #$doctorId'
          : _toStringOrNull(map['notes']),
      sourceType: 'patient_app',
      syncStatus: 'synced_future',
      createdByRole: 'patient',
      reviewStatus: 'accepted',
    );
  }

  Patient _fallbackPatient() {
    return Patient(
      patientId: _activePatientId,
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

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  int _toInt(dynamic value, {int fallback = 0}) {
    if (value is int) {
      return value;
    }
    if (value is double) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value) ?? fallback;
    }
    return fallback;
  }

  String _toId(dynamic value, {String fallback = ''}) {
    if (value == null) {
      return fallback;
    }
    if (value is String) {
      return value.isEmpty ? fallback : value;
    }
    return value.toString();
  }

  String _toString(dynamic value, {String fallback = ''}) {
    if (value == null) {
      return fallback;
    }
    final text = value.toString();
    if (text.isEmpty) {
      return fallback;
    }
    return text;
  }

  String? _toStringOrNull(dynamic value) {
    if (value == null) {
      return null;
    }
    final text = value.toString();
    if (text.isEmpty) {
      return null;
    }
    return text;
  }
}
