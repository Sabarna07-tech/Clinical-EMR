/// Integration Contract Models (Phase 29)
///
/// These are the request payload models that a future patient app or backend
/// can use to communicate with the doctor app's local integration layer.
///
/// Each model:
/// - Can be serialized/deserialized from JSON
/// - Must be validated before processing
/// - Must be audit logged when imported
/// - Is stored in the inbound queues for doctor review
library;

/// Base class for all inbound contract payloads
abstract class ContractPayload {
  String get contractVersion => '1.0';
  String get payloadType;

  Map<String, dynamic> toJson();

  /// Validate the payload structure and required fields
  List<String> validate();

  /// Check if payload is valid (empty validation errors)
  bool isValid() => validate().isEmpty;
}

/// Patient profile update from patient app or external EHR
///
/// Example:
/// ```json
/// {
///   "externalPatientId": "PAT-12345",
///   "name": "John Doe",
///   "age": 45,
///   "sex": "M",
///   "phone": "9876543210",
///   "alternateMobile": "9876543211",
///   "dateOfBirth": "1978-06-15",
///   "bloodGroup": "O+",
///   "allergies": "Penicillin, Peanuts",
///   "addressLine": "123 Main Street",
///   "city": "Mumbai",
///   "state": "Maharashtra",
///   "pincode": "400001",
///   "emergencyContact": "Jane Doe",
///   "emergencyPhone": "9876543212",
///   "preferredLanguage": "en"
/// }
/// ```
class PatientProfileUpdateRequest extends ContractPayload {
  final String? externalPatientId;
  final String name;
  final int age;
  final String sex;
  final String phone;
  final String? alternateMobile;
  final String? dateOfBirth;
  final String? bloodGroup;
  final String? allergies;
  final String? addressLine;
  final String? city;
  final String? state;
  final String? pincode;
  final String? emergencyContact;
  final String? emergencyPhone;
  final String? preferredLanguage;

  PatientProfileUpdateRequest({
    this.externalPatientId,
    required this.name,
    required this.age,
    required this.sex,
    required this.phone,
    this.alternateMobile,
    this.dateOfBirth,
    this.bloodGroup,
    this.allergies,
    this.addressLine,
    this.city,
    this.state,
    this.pincode,
    this.emergencyContact,
    this.emergencyPhone,
    this.preferredLanguage = 'en',
  });

  @override
  String get payloadType => 'patient_profile_update';

  @override
  Map<String, dynamic> toJson() => {
    'externalPatientId': externalPatientId,
    'name': name,
    'age': age,
    'sex': sex,
    'phone': phone,
    'alternateMobile': alternateMobile,
    'dateOfBirth': dateOfBirth,
    'bloodGroup': bloodGroup,
    'allergies': allergies,
    'addressLine': addressLine,
    'city': city,
    'state': state,
    'pincode': pincode,
    'emergencyContact': emergencyContact,
    'emergencyPhone': emergencyPhone,
    'preferredLanguage': preferredLanguage,
  };

  factory PatientProfileUpdateRequest.fromJson(Map<String, dynamic> json) =>
      PatientProfileUpdateRequest(
        externalPatientId: json['externalPatientId'],
        name: json['name'] ?? '',
        age: json['age'] ?? 0,
        sex: json['sex'] ?? 'M',
        phone: json['phone'] ?? '',
        alternateMobile: json['alternateMobile'],
        dateOfBirth: json['dateOfBirth'],
        bloodGroup: json['bloodGroup'],
        allergies: json['allergies'],
        addressLine: json['addressLine'],
        city: json['city'],
        state: json['state'],
        pincode: json['pincode'],
        emergencyContact: json['emergencyContact'],
        emergencyPhone: json['emergencyPhone'],
        preferredLanguage: json['preferredLanguage'],
      );

  @override
  List<String> validate() {
    final errors = <String>[];
    if (name.isEmpty) errors.add('name is required');
    if (age < 0 || age > 150) errors.add('age must be between 0 and 150');
    if (phone.isEmpty) errors.add('phone is required');
    if (!['M', 'F', 'O'].contains(sex)) errors.add('sex must be M, F, or O');
    return errors;
  }
}

/// Appointment request from patient app
///
/// Example:
/// ```json
/// {
///   "externalPatientId": "PAT-12345",
///   "preferredDate": "2025-03-20",
///   "preferredTimeRange": "10:00-12:00",
///   "specialty": "General Medicine",
///   "reasonForVisit": "Routine checkup",
///   "notes": "Patient has diabetes"
/// }
/// ```
class AppointmentRequestPayload extends ContractPayload {
  final String? externalPatientId;
  final String preferredDate;
  final String preferredTimeRange; // "HH:MM-HH:MM" format
  final String? specialty;
  final String reasonForVisit;
  final String? notes;

  AppointmentRequestPayload({
    this.externalPatientId,
    required this.preferredDate,
    required this.preferredTimeRange,
    this.specialty,
    required this.reasonForVisit,
    this.notes,
  });

  @override
  String get payloadType => 'appointment_request';

  @override
  Map<String, dynamic> toJson() => {
    'externalPatientId': externalPatientId,
    'preferredDate': preferredDate,
    'preferredTimeRange': preferredTimeRange,
    'specialty': specialty,
    'reasonForVisit': reasonForVisit,
    'notes': notes,
  };

  factory AppointmentRequestPayload.fromJson(Map<String, dynamic> json) =>
      AppointmentRequestPayload(
        externalPatientId: json['externalPatientId'],
        preferredDate: json['preferredDate'] ?? '',
        preferredTimeRange: json['preferredTimeRange'] ?? '10:00-11:00',
        specialty: json['specialty'],
        reasonForVisit: json['reasonForVisit'] ?? '',
        notes: json['notes'],
      );

  @override
  List<String> validate() {
    final errors = <String>[];
    if (preferredDate.isEmpty) errors.add('preferredDate is required');
    if (!_isValidDateFormat(preferredDate)) {
      errors.add('preferredDate must be YYYY-MM-DD');
    }
    if (reasonForVisit.isEmpty) errors.add('reasonForVisit is required');
    if (!_isValidTimeRange(preferredTimeRange)) {
      errors.add('preferredTimeRange must be HH:MM-HH:MM');
    }
    return errors;
  }

  bool _isValidDateFormat(String date) {
    try {
      DateTime.parse(date);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isValidTimeRange(String range) {
    final parts = range.split('-');
    if (parts.length != 2) return false;
    try {
      final pattern = RegExp(r'^\d{2}:\d{2}$');
      return pattern.hasMatch(parts[0]) && pattern.hasMatch(parts[1]);
    } catch (_) {
      return false;
    }
  }
}

/// Uploaded medical record or report from patient app
///
/// Example:
/// ```json
/// {
///   "externalPatientId": "PAT-12345",
///   "title": "Lab Report",
///   "category": "lab_report",
///   "description": "Complete blood count report",
///   "recordDate": "2025-03-15",
///   "fileName": "cbc_report.pdf",
///   "fileBase64": "JVBERi0xLjQKJeLjz9M..."
/// }
/// ```
class UploadedRecordPayload extends ContractPayload {
  final String? externalPatientId;
  final String title;
  final String category;
  final String? description;
  final String recordDate;
  final String fileName;
  final String? fileBase64;
  final String? fileMimeType;

  UploadedRecordPayload({
    this.externalPatientId,
    required this.title,
    required this.category,
    this.description,
    required this.recordDate,
    required this.fileName,
    this.fileBase64,
    this.fileMimeType,
  });

  @override
  String get payloadType => 'uploaded_record';

  @override
  Map<String, dynamic> toJson() => {
    'externalPatientId': externalPatientId,
    'title': title,
    'category': category,
    'description': description,
    'recordDate': recordDate,
    'fileName': fileName,
    'fileBase64': fileBase64,
    'fileMimeType': fileMimeType,
  };

  factory UploadedRecordPayload.fromJson(Map<String, dynamic> json) =>
      UploadedRecordPayload(
        externalPatientId: json['externalPatientId'],
        title: json['title'] ?? '',
        category: json['category'] ?? 'other',
        description: json['description'],
        recordDate:
            json['recordDate'] ??
            DateTime.now().toIso8601String().split('T')[0],
        fileName: json['fileName'] ?? 'document',
        fileBase64: json['fileBase64'],
        fileMimeType: json['fileMimeType'],
      );

  @override
  List<String> validate() {
    final errors = <String>[];
    if (title.isEmpty) errors.add('title is required');
    if (category.isEmpty) errors.add('category is required');
    if (recordDate.isEmpty) errors.add('recordDate is required');
    if (!_isValidDateFormat(recordDate)) {
      errors.add('recordDate must be YYYY-MM-DD');
    }
    if (fileName.isEmpty) errors.add('fileName is required');
    return errors;
  }

  bool _isValidDateFormat(String date) {
    try {
      DateTime.parse(date);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Patient vitals reading from monitoring device or patient app
///
/// Example:
/// ```json
/// {
///   "externalPatientId": "PAT-12345",
///   "vitalType": "blood_pressure",
///   "value": 120,
///   "value2": 80,
///   "unit": "mmHg",
///   "recordedAt": "2025-03-15T14:30:00Z",
///   "notes": "Taken at home"
/// }
/// ```
class PatientVitalsPayload extends ContractPayload {
  final String? externalPatientId;
  final String
  vitalType; // weight, height, blood_pressure, pulse, temperature, spo2, blood_glucose
  final double value;
  final double? value2;
  final String unit;
  final String recordedAt;
  final String? notes;
  final String? sourceDevice; // e.g. "smart_scale_v1", "pulse_oximeter_x200"

  PatientVitalsPayload({
    this.externalPatientId,
    required this.vitalType,
    required this.value,
    this.value2,
    required this.unit,
    required this.recordedAt,
    this.notes,
    this.sourceDevice,
  });

  @override
  String get payloadType => 'patient_vitals';

  @override
  Map<String, dynamic> toJson() => {
    'externalPatientId': externalPatientId,
    'vitalType': vitalType,
    'value': value,
    'value2': value2,
    'unit': unit,
    'recordedAt': recordedAt,
    'notes': notes,
    'sourceDevice': sourceDevice,
  };

  factory PatientVitalsPayload.fromJson(Map<String, dynamic> json) =>
      PatientVitalsPayload(
        externalPatientId: json['externalPatientId'],
        vitalType: json['vitalType'] ?? '',
        value: (json['value'] as num?)?.toDouble() ?? 0.0,
        value2: (json['value2'] as num?)?.toDouble(),
        unit: json['unit'] ?? '',
        recordedAt: json['recordedAt'] ?? DateTime.now().toIso8601String(),
        notes: json['notes'],
        sourceDevice: json['sourceDevice'],
      );

  @override
  List<String> validate() {
    final errors = <String>[];
    if (vitalType.isEmpty) errors.add('vitalType is required');
    if (value < 0 && vitalType != 'temperature') {
      errors.add('value cannot be negative for $vitalType');
    }
    if (unit.isEmpty) errors.add('unit is required');
    if (recordedAt.isEmpty) errors.add('recordedAt is required');
    if (!_isValidDateTimeFormat(recordedAt)) {
      errors.add('recordedAt must be valid ISO-8601 datetime');
    }
    return errors;
  }

  bool _isValidDateTimeFormat(String dateTime) {
    try {
      DateTime.parse(dateTime);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Reminder acknowledgement or event from patient app
///
/// Example:
/// ```json
/// {
///   "externalPatientId": "PAT-12345",
///   "reminderId": "REM-789",
///   "reminderType": "medication",
///   "reminderTitle": "Take diabetes medication",
///   "eventType": "acknowledged",
///   "eventTimestamp": "2025-03-15T08:30:00Z",
///   "notes": "Taken with breakfast"
/// }
/// ```
class ReminderEventPayload extends ContractPayload {
  final String? externalPatientId;
  final String? reminderId;
  final String reminderType;
  final String reminderTitle;
  final String
  eventType; // acknowledged, snoozed, dismissed, in_progress, completed
  final String eventTimestamp;
  final String? notes;

  ReminderEventPayload({
    this.externalPatientId,
    this.reminderId,
    required this.reminderType,
    required this.reminderTitle,
    required this.eventType,
    required this.eventTimestamp,
    this.notes,
  });

  @override
  String get payloadType => 'reminder_event';

  @override
  Map<String, dynamic> toJson() => {
    'externalPatientId': externalPatientId,
    'reminderId': reminderId,
    'reminderType': reminderType,
    'reminderTitle': reminderTitle,
    'eventType': eventType,
    'eventTimestamp': eventTimestamp,
    'notes': notes,
  };

  factory ReminderEventPayload.fromJson(Map<String, dynamic> json) =>
      ReminderEventPayload(
        externalPatientId: json['externalPatientId'],
        reminderId: json['reminderId'],
        reminderType: json['reminderType'] ?? '',
        reminderTitle: json['reminderTitle'] ?? '',
        eventType: json['eventType'] ?? 'acknowledged',
        eventTimestamp:
            json['eventTimestamp'] ?? DateTime.now().toIso8601String(),
        notes: json['notes'],
      );

  @override
  List<String> validate() {
    final errors = <String>[];
    if (reminderType.isEmpty) errors.add('reminderType is required');
    if (reminderTitle.isEmpty) errors.add('reminderTitle is required');
    if (![
      'acknowledged',
      'snoozed',
      'dismissed',
      'in_progress',
      'completed',
    ].contains(eventType)) {
      errors.add(
        'eventType must be one of: acknowledged, snoozed, dismissed, in_progress, completed',
      );
    }
    if (eventTimestamp.isEmpty) errors.add('eventTimestamp is required');
    if (!_isValidDateTimeFormat(eventTimestamp)) {
      errors.add('eventTimestamp must be valid ISO-8601 datetime');
    }
    return errors;
  }

  bool _isValidDateTimeFormat(String dateTime) {
    try {
      DateTime.parse(dateTime);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Contract payload factory for creating payloads from JSON with type detection
class ContractPayloadFactory {
  static ContractPayload? fromJson(Map<String, dynamic> json) {
    final type = json['payloadType'] ?? json['type'];

    switch (type) {
      case 'patient_profile_update':
        return PatientProfileUpdateRequest.fromJson(json);
      case 'appointment_request':
        return AppointmentRequestPayload.fromJson(json);
      case 'uploaded_record':
        return UploadedRecordPayload.fromJson(json);
      case 'patient_vitals':
        return PatientVitalsPayload.fromJson(json);
      case 'reminder_event':
        return ReminderEventPayload.fromJson(json);
      default:
        return null;
    }
  }
}
