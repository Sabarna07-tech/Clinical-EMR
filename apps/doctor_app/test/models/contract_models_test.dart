import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/contract_models.dart';

void main() {
  group('Contract Models - Phase 29', () {
    group('PatientProfileUpdateRequest', () {
      test('should create valid instance from JSON', () {
        final json = {
          'externalPatientId': 'EXT-PAT-001',
          'name': 'John Doe',
          'age': 45,
          'sex': 'M',
          'phone': '9876543210',
          'dateOfBirth': '1979-06-15',
          'bloodGroup': 'O+',
          'allergies': 'Penicillin',
        };

        final request = PatientProfileUpdateRequest.fromJson(json);

        expect(request.externalPatientId, equals('EXT-PAT-001'));
        expect(request.name, equals('John Doe'));
        expect(request.age, equals(45));
        expect(request.sex, equals('M'));
        expect(request.phone, equals('9876543210'));
        expect(request.bloodGroup, equals('O+'));
      });

      test('should validate required fields', () {
        final invalidRequest = PatientProfileUpdateRequest(
          name: '',
          age: 45,
          sex: 'M',
          phone: '9876543210',
        );

        final errors = invalidRequest.validate();
        expect(errors, contains('name is required'));
      });

      test('should validate age range', () {
        final invalidRequest = PatientProfileUpdateRequest(
          name: 'John Doe',
          age: 200,
          sex: 'M',
          phone: '9876543210',
        );

        final errors = invalidRequest.validate();
        expect(errors, contains(contains('age')));
      });

      test('should validate sex field', () {
        final invalidRequest = PatientProfileUpdateRequest(
          name: 'John Doe',
          age: 45,
          sex: 'X',
          phone: '9876543210',
        );

        final errors = invalidRequest.validate();
        expect(errors, contains(contains('sex')));
      });

      test('should pass validation with valid data', () {
        final validRequest = PatientProfileUpdateRequest(
          name: 'John Doe',
          age: 45,
          sex: 'M',
          phone: '9876543210',
        );

        expect(validRequest.isValid(), isTrue);
      });

      test('should serialize to JSON', () {
        final request = PatientProfileUpdateRequest(
          name: 'Jane Doe',
          age: 35,
          sex: 'F',
          phone: '9123456789',
          bloodGroup: 'AB-',
        );

        final json = request.toJson();

        expect(json['name'], equals('Jane Doe'));
        expect(json['age'], equals(35));
        expect(json['bloodGroup'], equals('AB-'));
      });

      test('payloadType should be patient_profile_update', () {
        final request = PatientProfileUpdateRequest(
          name: 'John Doe',
          age: 45,
          sex: 'M',
          phone: '9876543210',
        );

        expect(request.payloadType, equals('patient_profile_update'));
      });
    });

    group('AppointmentRequestPayload', () {
      test('should create valid instance from JSON', () {
        final json = {
          'externalPatientId': 'EXT-PAT-001',
          'preferredDate': '2025-03-25',
          'preferredTimeRange': '10:00-12:00',
          'reasonForVisit': 'Checkup',
          'specialty': 'General Medicine',
        };

        final request = AppointmentRequestPayload.fromJson(json);

        expect(request.externalPatientId, equals('EXT-PAT-001'));
        expect(request.preferredDate, equals('2025-03-25'));
        expect(request.preferredTimeRange, equals('10:00-12:00'));
        expect(request.reasonForVisit, equals('Checkup'));
      });

      test('should validate date format', () {
        final invalidRequest = AppointmentRequestPayload(
          preferredDate: 'invalid-date',
          preferredTimeRange: '10:00-12:00',
          reasonForVisit: 'Checkup',
        );

        final errors = invalidRequest.validate();
        expect(errors, contains(contains('preferredDate')));
      });

      test('should validate time range format', () {
        final invalidRequest = AppointmentRequestPayload(
          preferredDate: '2025-03-25',
          preferredTimeRange: 'invalid-range',
          reasonForVisit: 'Checkup',
        );

        final errors = invalidRequest.validate();
        expect(errors, contains(contains('preferredTimeRange')));
      });

      test('should pass validation with valid data', () {
        final validRequest = AppointmentRequestPayload(
          preferredDate: '2025-03-25',
          preferredTimeRange: '10:00-12:00',
          reasonForVisit: 'Checkup',
        );

        expect(validRequest.isValid(), isTrue);
      });

      test('payloadType should be appointment_request', () {
        final request = AppointmentRequestPayload(
          preferredDate: '2025-03-25',
          preferredTimeRange: '10:00-12:00',
          reasonForVisit: 'Checkup',
        );

        expect(request.payloadType, equals('appointment_request'));
      });
    });

    group('UploadedRecordPayload', () {
      test('should create valid instance from JSON', () {
        final json = {
          'title': 'Blood Test Report',
          'category': 'lab_report',
          'recordDate': '2025-03-15',
          'fileName': 'report.pdf',
        };

        final payload = UploadedRecordPayload.fromJson(json);

        expect(payload.title, equals('Blood Test Report'));
        expect(payload.category, equals('lab_report'));
        expect(payload.recordDate, equals('2025-03-15'));
      });

      test('should validate required fields', () {
        final invalidPayload = UploadedRecordPayload(
          title: '',
          category: '',
          recordDate: '2025-03-15',
          fileName: 'report.pdf',
        );

        final errors = invalidPayload.validate();
        expect(errors, contains('title is required'));
        expect(errors, contains('category is required'));
      });

      test('should pass validation with valid data', () {
        final validPayload = UploadedRecordPayload(
          title: 'Blood Test',
          category: 'lab_report',
          recordDate: '2025-03-15',
          fileName: 'report.pdf',
        );

        expect(validPayload.isValid(), isTrue);
      });

      test('payloadType should be uploaded_record', () {
        final payload = UploadedRecordPayload(
          title: 'Report',
          category: 'lab_report',
          recordDate: '2025-03-15',
          fileName: 'report.pdf',
        );

        expect(payload.payloadType, equals('uploaded_record'));
      });
    });

    group('PatientVitalsPayload', () {
      test('should create valid instance from JSON', () {
        final json = {
          'vitalType': 'blood_pressure',
          'value': 120,
          'value2': 80,
          'unit': 'mmHg',
          'recordedAt': '2025-03-15T14:30:00Z',
          'sourceDevice': 'BP_Monitor',
        };

        final payload = PatientVitalsPayload.fromJson(json);

        expect(payload.vitalType, equals('blood_pressure'));
        expect(payload.value, equals(120));
        expect(payload.value2, equals(80));
        expect(payload.unit, equals('mmHg'));
      });

      test('should validate vital type requirement', () {
        final invalidPayload = PatientVitalsPayload(
          vitalType: '',
          value: 120,
          unit: 'mmHg',
          recordedAt: '2025-03-15T14:30:00Z',
        );

        final errors = invalidPayload.validate();
        expect(errors, contains('vitalType is required'));
      });

      test('should validate datetime format', () {
        final invalidPayload = PatientVitalsPayload(
          vitalType: 'blood_pressure',
          value: 120,
          unit: 'mmHg',
          recordedAt: 'invalid-datetime',
        );

        final errors = invalidPayload.validate();
        expect(errors, contains(contains('recordedAt')));
      });

      test('should pass validation with valid data', () {
        final validPayload = PatientVitalsPayload(
          vitalType: 'blood_pressure',
          value: 120,
          unit: 'mmHg',
          recordedAt: '2025-03-15T14:30:00Z',
        );

        expect(validPayload.isValid(), isTrue);
      });

      test('payloadType should be patient_vitals', () {
        final payload = PatientVitalsPayload(
          vitalType: 'blood_pressure',
          value: 120,
          unit: 'mmHg',
          recordedAt: '2025-03-15T14:30:00Z',
        );

        expect(payload.payloadType, equals('patient_vitals'));
      });
    });

    group('ReminderEventPayload', () {
      test('should create valid instance from JSON', () {
        final json = {
          'reminderType': 'medication',
          'reminderTitle': 'Take medication',
          'eventType': 'acknowledged',
          'eventTimestamp': '2025-03-15T08:30:00Z',
        };

        final payload = ReminderEventPayload.fromJson(json);

        expect(payload.reminderType, equals('medication'));
        expect(payload.reminderTitle, equals('Take medication'));
        expect(payload.eventType, equals('acknowledged'));
      });

      test('should validate event type', () {
        final invalidPayload = ReminderEventPayload(
          reminderType: 'medication',
          reminderTitle: 'Take medication',
          eventType: 'invalid_type',
          eventTimestamp: '2025-03-15T08:30:00Z',
        );

        final errors = invalidPayload.validate();
        expect(errors, contains(contains('eventType')));
      });

      test('should accept valid event types', () {
        final validTypes = [
          'acknowledged',
          'snoozed',
          'dismissed',
          'in_progress',
          'completed',
        ];

        for (final type in validTypes) {
          final payload = ReminderEventPayload(
            reminderType: 'medication',
            reminderTitle: 'Reminder',
            eventType: type,
            eventTimestamp: '2025-03-15T08:30:00Z',
          );

          expect(
            payload.isValid(),
            isTrue,
            reason: 'Should accept event type: $type',
          );
        }
      });

      test('payloadType should be reminder_event', () {
        final payload = ReminderEventPayload(
          reminderType: 'medication',
          reminderTitle: 'Reminder',
          eventType: 'acknowledged',
          eventTimestamp: '2025-03-15T08:30:00Z',
        );

        expect(payload.payloadType, equals('reminder_event'));
      });
    });

    group('ContractPayloadFactory', () {
      test('should create PatientProfileUpdateRequest from JSON with type', () {
        final json = {
          'payloadType': 'patient_profile_update',
          'name': 'John Doe',
          'age': 45,
          'sex': 'M',
          'phone': '9876543210',
        };

        final payload = ContractPayloadFactory.fromJson(json);

        expect(payload, isA<PatientProfileUpdateRequest>());
      });

      test('should create AppointmentRequestPayload from JSON with type', () {
        final json = {
          'payloadType': 'appointment_request',
          'preferredDate': '2025-03-25',
          'preferredTimeRange': '10:00-12:00',
          'reasonForVisit': 'Checkup',
        };

        final payload = ContractPayloadFactory.fromJson(json);

        expect(payload, isA<AppointmentRequestPayload>());
      });

      test('should return null for unknown payload type', () {
        final json = {'payloadType': 'unknown_type'};

        final payload = ContractPayloadFactory.fromJson(json);

        expect(payload, isNull);
      });

      test('should handle missing payloadType gracefully', () {
        final json = {'name': 'John Doe'};

        final payload = ContractPayloadFactory.fromJson(json);

        expect(payload, isNull);
      });
    });
  });
}
