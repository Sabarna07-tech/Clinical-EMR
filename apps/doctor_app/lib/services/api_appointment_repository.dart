import 'dart:convert';

import 'package:clinic_domain/models/appointment.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';

class ApiAppointmentRepository {
  ApiAppointmentRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  String? _sessionClinicId;

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<Map<String, String>> _authHeaders() async {
    const secureStorage = FlutterSecureStorage();
    final token = await secureStorage.read(key: 'jwt_token');
    return {if (token != null) 'Authorization': 'Bearer $token'};
  }

  void updateSession({String? clinicId}) {
    if (clinicId == null || clinicId.trim().isEmpty || _isZeroUuid(clinicId)) {
      _sessionClinicId = null;
      return;
    }
    _sessionClinicId = clinicId;
  }

  Future<List<Appointment>> getAppointments({
    String? status,
    String? doctorId,
  }) async {
    final clinicId = _sessionClinicId;
    if (clinicId == null) {
      AppLogger.e(
        'ApiAppointmentRepository: skipped getAppointments because clinic session is missing.',
      );
      return const <Appointment>[];
    }

    final queryParameters = <String, String>{'clinic_id': clinicId};
    if (status != null && status.isNotEmpty) {
      queryParameters['status'] = status;
    }
    if (doctorId != null) {
      queryParameters['doctor_id'] = doctorId;
    }

    final uri = Uri.parse(
      '$_baseUrl/v1/appointments',
    ).replace(queryParameters: queryParameters);

    try {
      final response = await _client.get(uri, headers: await _authHeaders());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'ApiAppointmentRepository: getAppointments failed - ${response.statusCode} ${response.body}',
        );
        return const <Appointment>[];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const <Appointment>[];

      final items = <Appointment>[];
      for (final row in decoded) {
        if (row is! Map) continue;
        final map = Map<String, dynamic>.from(row);
        final parsed = _parseAppointment(map);
        if (parsed != null) {
          items.add(parsed);
        }
      }
      AppLogger.i(
        'ApiAppointmentRepository: getAppointments returned ${items.length} rows for clinicId=$clinicId',
      );
      return items;
    } catch (_) {
      return const <Appointment>[];
    }
  }

  Future<bool> approveAppointment(String id) async {
    return _patchStatus(id, 'approve');
  }

  Future<bool> rejectAppointment(String id) async {
    return _patchStatus(id, 'reject');
  }

  Future<bool> _patchStatus(String id, String action) async {
    if (id.trim().isEmpty) return false;
    final clinicId = _sessionClinicId;
    if (clinicId == null) {
      AppLogger.e(
        'ApiAppointmentRepository: skipped $action because clinic session is missing.',
      );
      return false;
    }

    final uri = Uri.parse(
      '$_baseUrl/v1/appointments/$id/$action',
    ).replace(queryParameters: {'clinic_id': clinicId});

    try {
      final response = await _client.patch(
        uri,
        headers: await _authHeaders(),
      );
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  bool _isZeroUuid(String value) {
    return value.trim() == '00000000-0000-0000-0000-000000000000';
  }

  Appointment? _parseAppointment(Map<String, dynamic> raw) {
    String? asId(dynamic value) {
      if (value == null) return null;
      final id = value.toString();
      return id.isEmpty ? null : id;
    }

    final patientId = asId(raw['patient_id']);
    final appointmentDate = (raw['date'] ?? raw['appointment_date'] ?? '')
        .toString();
    final appointmentTime = (raw['time'] ?? raw['appointment_time'] ?? '')
        .toString();
    if (patientId == null ||
        appointmentDate.isEmpty ||
        appointmentTime.isEmpty) {
      return null;
    }

    return Appointment(
      id: asId(raw['id']),
      patientId: patientId,
      appointmentDate: appointmentDate,
      appointmentTime: appointmentTime,
      status: (raw['status'] ?? 'pending').toString(),
      reason: raw['reason']?.toString(),
      notes: raw['notes']?.toString(),
      sourceType: 'patient_app',
      sourceReferenceId: raw['id']?.toString(),
      syncStatus: 'synced_future',
      createdByRole: 'patient',
      reviewStatus: raw['status']?.toString(),
    );
  }
}
