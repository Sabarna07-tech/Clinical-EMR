import 'package:clinic_domain/models/patient.dart';

class PatientAuthResponse {
  const PatientAuthResponse({
    required this.patientId,
    this.clinicId,
    this.patient,
    this.accessToken,
    this.refreshToken,
  });

  final String patientId;
  final String? clinicId;
  final Patient? patient;
  final String? accessToken;
  final String? refreshToken;

  factory PatientAuthResponse.fromJson(Map<String, dynamic> json) {
    final patientPayload = _asMap(json['patient']);
    final patientId =
        _toId(
          json['patient_id'] ?? json['patientId'] ?? json['id'] ?? patientPayload?['id'],
        ) ??
        '';

    return PatientAuthResponse(
      patientId: patientId,
      clinicId: _toId(json['clinic_id'] ?? json['clinicId']),
      patient: patientPayload == null ? null : _toPatient(patientPayload),
      accessToken: _toNullableString(json['access_token'] ?? json['accessToken']),
      refreshToken: _toNullableString(json['refresh_token'] ?? json['refreshToken']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'patient_id': patientId,
      if (clinicId != null && clinicId!.isNotEmpty) 'clinic_id': clinicId,
      if (patient != null) 'patient': _patientToJson(patient!),
    };
  }

  static String? _toId(dynamic value) {
    if (value == null) {
      return null;
    }
    final id = value.toString().trim();
    if (id.isEmpty) {
      return null;
    }
    return id;
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  static Patient _toPatient(Map<String, dynamic> map) {
    return Patient(
      patientId: _toId(map['id'] ?? map['patient_id']),
      name: (map['name'] ?? '').toString(),
      age: _toInt(map['age']),
      sex: (map['sex'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      address: (map['address'] ?? '').toString(),
      createdAt: (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
      bloodGroup: _toNullableString(map['blood_group']),
      allergies: (map['allergies'] ?? '').toString(),
      emergencyContact: _toNullableString(map['emergency_contact']),
      emergencyPhone: _toNullableString(map['emergency_phone']),
      addressLine: _toNullableString(map['address_line']),
      city: _toNullableString(map['city']),
      state: _toNullableString(map['state']),
      pincode: _toNullableString(map['pincode']),
      profileSource: 'future_patient_app',
    );
  }

  static Map<String, dynamic> _patientToJson(Patient patient) {
    return {
      'id': patient.patientId,
      'name': patient.name,
      'age': patient.age,
      'sex': patient.sex,
      'phone': patient.phone,
      'address': patient.address,
      'created_at': patient.createdAt,
      'blood_group': patient.bloodGroup,
      'allergies': patient.allergies,
      'emergency_contact': patient.emergencyContact,
      'emergency_phone': patient.emergencyPhone,
      'address_line': patient.addressLine,
      'city': patient.city,
      'state': patient.state,
      'pincode': patient.pincode,
    };
  }

  static String? _toNullableString(dynamic value) {
    if (value == null) {
      return null;
    }
    final text = value.toString().trim();
    if (text.isEmpty) {
      return null;
    }
    return text;
  }

  static int _toInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value) ?? 0;
    }
    return 0;
  }
}
