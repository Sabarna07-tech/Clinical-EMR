import 'dart:convert';

import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/reminder_template.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/api_config.dart';
import 'mock_patient_repository.dart';

class ApiPatientRepository extends MockPatientRepository {
  ApiPatientRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  static const String _fallbackClinicId =
      '00000000-0000-0000-0000-000000000000';
  static const String _fallbackPatientId =
      '00000000-0000-0000-0000-000000000000';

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

  Future<Map<String, String>> _buildHeaders() async {
    const storage = FlutterSecureStorage();
    final token = await storage.read(key: 'jwt_token');
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  @override
  Future<List<Patient>> getFamilyMembers({String? patientId}) async {
    final resolvedPatientId = patientId ?? _activePatientId;
    if (resolvedPatientId == _fallbackPatientId) return const <Patient>[];

    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$resolvedPatientId/family',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final response = await _client.get(uri, headers: await _buildHeaders());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <Patient>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        return const <Patient>[];
      }

      return decoded
          .whereType<Map<String, dynamic>>()
          .map(_toFamilyPatient)
          .toList(growable: false);
    } catch (_) {
      return const <Patient>[];
    }
  }

  @override
  Future<bool> addFamilyMember({
    required String name,
    required String phone,
    required String relationshipType,
  }) async {
    final patientId = _activePatientId;
    if (patientId == _fallbackPatientId) return false;

    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$patientId/family',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final response = await _client.post(
        uri,
        headers: await _buildHeaders(),
        body: jsonEncode({
          'name': name,
          'phone': phone,
          'relationship_type': relationshipType,
        }),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Patient _toFamilyPatient(Map<String, dynamic> map) {
    return Patient(
      patientId: _toId(map['id']),
      name: _toString(map['name'], fallback: 'Family Member'),
      age: _toInt(map['age'], fallback: 0),
      sex: _toString(map['sex']),
      phone: _toString(map['phone']),
      address: _toString(map['address']),
      createdAt: _toString(
        map['created_at'],
        fallback: DateTime.now().toIso8601String(),
      ),
      profileSource: 'future_patient_app',
    );
  }

  @override
  Future<Patient> getCurrentPatient() async {
    return getCurrentPatientProfile();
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
      final response = await _client.get(uri, headers: await _buildHeaders());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception("Failed to load profile");
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw Exception("Invalid profile data");
      }

      return _toPatient(decoded);
    } catch (_) {
      throw Exception("Failed to load profile");
    }
  }

  @override
  Future<Patient> getPatientProfile(String patientId) async {
    return getCurrentPatientProfile(patientId: patientId);
  }

  @override
  Future<bool> updatePatientProfile(Map<String, dynamic> updates) async {
    final patientId = _activePatientId;
    if (patientId == _fallbackPatientId) return false;

    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$patientId',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final response = await _client.patch(
        uri,
        headers: await _buildHeaders(),
        body: jsonEncode(updates),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> linkAbhaId(String abhaId) async {
    final patientId = _activePatientId;
    if (patientId == _fallbackPatientId) return false;

    final uri =
        Uri.parse(
          '${ApiConfig.getBaseUrl()}/v1/patients/$patientId/abha/link',
        ).replace(
          queryParameters: {'clinic_id': _activeClinicId, 'abha_id': abhaId},
        );

    try {
      final response = await _client.post(uri, headers: await _buildHeaders());
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Map<String, bool>> getConsents(String patientId) async {
    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$patientId/consents',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});
    try {
      final response = await _client.get(uri, headers: await _buildHeaders());
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          final consents = <String, bool>{};
          for (final item in decoded) {
            if (item is Map) {
              consents[item['consent_type']] = item['status'] == 'granted';
            }
          }
          return consents;
        }
      }
    } catch (_) {}
    return super.getConsents(patientId);
  }

  @override
  Future<bool> toggleConsent(String type, bool value) async {
    final patientId = _activePatientId;
    if (patientId == _fallbackPatientId) return false;

    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$patientId/consents',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final payload = {
        'consent_type': type,
        'status': value ? 'granted' : 'revoked',
      };
      final response = await _client.post(
        uri,
        headers: await _buildHeaders(),
        body: jsonEncode(payload),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> uploadRecord(
    String filePath,
    String reportType,
    String category, {
    String? visitId,
  }) async {
    final patientId = _activePatientId;
    if (patientId == _fallbackPatientId) return false;

    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/reports',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final request = http.MultipartRequest('POST', uri)
        ..fields['patient_id'] = patientId
        ..fields['title'] = reportType
        ..fields['record_type'] = category;

      if (visitId != null) {
        request.fields['visit_id'] = visitId;
      }

      request.files.add(await http.MultipartFile.fromPath('file', filePath));
      final hdrs = await _buildHeaders();
      if (hdrs.containsKey('Authorization')) {
        request.headers['Authorization'] = hdrs['Authorization']!;
      }
      final response = await _client.send(request);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Doctor>> getAvailableDoctors(String clinicId) async {
    final uri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/doctors',
    ).replace(queryParameters: {'clinic_id': clinicId});

    try {
      final response = await _client.get(uri, headers: await _buildHeaders());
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
      final response = await _client.get(uri, headers: await _buildHeaders());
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
  Future<bool> bookAppointment(
    String patientId,
    String clinicId,
    String doctorId,
    DateTime slot,
  ) async {
    final appointmentDate = _formatDate(slot);
    final appointmentTime =
        '${slot.hour.toString().padLeft(2, '0')}:${slot.minute.toString().padLeft(2, '0')}';

    final payload = <String, dynamic>{
      'clinic_id': clinicId,
      'patient_id': patientId,
      'doctor_id': doctorId,
      'appointment_date': appointmentDate,
      'appointment_time': appointmentTime,
      'status': 'booked',
      'reason': 'General consultation',
    };

    final uri = Uri.parse('${ApiConfig.getBaseUrl()}/v1/appointments');

    try {
      final response = await _client.post(
        uri,
        headers: await _buildHeaders(),
        body: jsonEncode(payload),
      );

      final success = response.statusCode >= 200 && response.statusCode < 300;
      if (success) {
        _appointments.add(
          Appointment(
            id: _toId(DateTime.now().millisecondsSinceEpoch.toString()),
            patientId: patientId,
            appointmentDate: appointmentDate,
            appointmentTime: appointmentTime,
            status: 'booked',
            reason: 'General consultation',
            notes: 'Doctor #$doctorId',
            sourceType: 'patient_app',
            syncStatus: 'synced_future',
            createdByRole: 'patient',
            reviewStatus: 'pending',
          ),
        );
      }
      return success;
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
        headers: await _buildHeaders(),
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
      final response = await _client.get(uri, headers: await _buildHeaders());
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
      final response = await _client.get(uri, headers: await _buildHeaders());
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
      final response = await _client.get(uri, headers: await _buildHeaders());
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
    try {
      final recordsResponse = await _client.get(
        recordsUri,
        headers: await _buildHeaders(),
      );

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

      timeline.addAll(await getPatientVisits(patientId));

      timeline.sort((a, b) => b.date.compareTo(a.date));
      return timeline;
    } catch (_) {
      return const <Report>[];
    }
  }

  @override
  Future<List<Report>> getPatientVisits(String patientId) async {
    final visitsUri = Uri.parse(
      '${ApiConfig.getBaseUrl()}/v1/patients/$patientId/visits',
    ).replace(queryParameters: {'clinic_id': _activeClinicId});

    try {
      final visitsResponse = await _client.get(
        visitsUri,
        headers: await _buildHeaders(),
      );
      if (visitsResponse.statusCode < 200 || visitsResponse.statusCode >= 300) {
        return const <Report>[];
      }

      final decodedVisits = jsonDecode(visitsResponse.body);
      if (decodedVisits is! List) {
        return const <Report>[];
      }

      final visitReports = <Report>[];
      for (final item in decodedVisits) {
        if (item is! Map) {
          continue;
        }

        final visitMap = Map<String, dynamic>.from(item);
        visitReports.addAll(_toVisitReports(visitMap));
      }

      return visitReports;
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

  int _compareAppointments(Appointment a, Appointment b) {
    final aDateTime =
        DateTime.tryParse('${a.appointmentDate}T${a.appointmentTime}') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final bDateTime =
        DateTime.tryParse('${b.appointmentDate}T${b.appointmentTime}') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return aDateTime.compareTo(bDateTime);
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
