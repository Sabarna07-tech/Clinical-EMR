import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/contract_models.dart';
import 'package:clinic_emr/services/import_adapter_service.dart';

void main() {
  group('ImportAdapterService - Phase 29', () {
    late ImportAdapterService adapter;

    setUp(() {
      adapter = ImportAdapterService();
    });

    group('Validation Processing', () {
      test('should throw ValidationException on invalid payload', () async {
        // Create invalid payload (negative age)
        final invalidPayload = PatientProfileUpdateRequest(
          name: '',
          age: 45,
          sex: 'M',
          phone: '9876543210',
        );

        expect(
          () => adapter.processContractPayload(payload: invalidPayload),
          throwsA(isA<ValidationException>()),
        );
      });

      test(
        'should throw ValidationException for invalid appointment request',
        () async {
          final invalidPayload = AppointmentRequestPayload(
            preferredDate: 'invalid-date',
            preferredTimeRange: '10:00-12:00',
            reasonForVisit: 'Checkup',
          );

          expect(
            () => adapter.processContractPayload(payload: invalidPayload),
            throwsA(isA<ValidationException>()),
          );
        },
      );
    });

    group('Payload Factory', () {
      test('should create correct payload type from factory', () {
        final patientProfileJson = {
          'payloadType': 'patient_profile_update',
          'name': 'John Doe',
          'age': 45,
          'sex': 'M',
          'phone': '9876543210',
        };

        final payload = ContractPayloadFactory.fromJson(patientProfileJson);

        expect(payload, isA<PatientProfileUpdateRequest>());
        expect(payload!.payloadType, equals('patient_profile_update'));
      });

      test('should handle all payload types', () {
        final fixtures = [
          {
            'input': {
              'payloadType': 'patient_profile_update',
              'name': 'John',
              'age': 45,
              'sex': 'M',
              'phone': '9876543210',
            },
            'type': PatientProfileUpdateRequest,
          },
          {
            'input': {
              'payloadType': 'appointment_request',
              'preferredDate': '2025-03-25',
              'preferredTimeRange': '10:00-12:00',
              'reasonForVisit': 'Checkup',
            },
            'type': AppointmentRequestPayload,
          },
          {
            'input': {
              'payloadType': 'uploaded_record',
              'title': 'Report',
              'category': 'lab_report',
              'recordDate': '2025-03-15',
              'fileName': 'report.pdf',
            },
            'type': UploadedRecordPayload,
          },
          {
            'input': {
              'payloadType': 'patient_vitals',
              'vitalType': 'blood_pressure',
              'value': 120,
              'unit': 'mmHg',
              'recordedAt': '2025-03-15T14:30:00Z',
            },
            'type': PatientVitalsPayload,
          },
          {
            'input': {
              'payloadType': 'reminder_event',
              'reminderType': 'medication',
              'reminderTitle': 'Take meds',
              'eventType': 'acknowledged',
              'eventTimestamp': '2025-03-15T08:30:00Z',
            },
            'type': ReminderEventPayload,
          },
        ];

        for (final fixture in fixtures) {
          final input = fixture['input'] as Map<String, dynamic>;
          final payload = ContractPayloadFactory.fromJson(input);
          expect(
            payload?.runtimeType,
            equals(fixture['type']),
            reason:
                'Failed for payload type: ${input['payloadType']}',
          );
        }
      });
    });

    group('Payload Serialization', () {
      test('PatientProfileUpdateRequest should round-trip through JSON', () {
        final original = PatientProfileUpdateRequest(
          externalPatientId: 'EXT-PAT-001',
          name: 'John Doe',
          age: 45,
          sex: 'M',
          phone: '9876543210',
          bloodGroup: 'O+',
          allergies: 'Penicillin',
          city: 'Mumbai',
        );

        final json = original.toJson();
        final reconstructed = PatientProfileUpdateRequest.fromJson(json);

        expect(reconstructed.name, equals(original.name));
        expect(reconstructed.age, equals(original.age));
        expect(reconstructed.phone, equals(original.phone));
        expect(reconstructed.bloodGroup, equals(original.bloodGroup));
      });

      test('AppointmentRequestPayload should round-trip through JSON', () {
        final original = AppointmentRequestPayload(
          preferredDate: '2025-03-25',
          preferredTimeRange: '10:00-12:00',
          specialty: 'General Medicine',
          reasonForVisit: 'Checkup',
          notes: 'Patient has history of hypertension',
        );

        final json = original.toJson();
        final reconstructed = AppointmentRequestPayload.fromJson(json);

        expect(reconstructed.preferredDate, equals(original.preferredDate));
        expect(reconstructed.reasonForVisit, equals(original.reasonForVisit));
      });

      test('PatientVitalsPayload should round-trip through JSON', () {
        final original = PatientVitalsPayload(
          vitalType: 'blood_pressure',
          value: 120,
          value2: 80,
          unit: 'mmHg',
          recordedAt: '2025-03-15T14:30:00Z',
          sourceDevice: 'BP_Monitor_v2',
        );

        final json = original.toJson();
        final reconstructed = PatientVitalsPayload.fromJson(json);

        expect(reconstructed.vitalType, equals(original.vitalType));
        expect(reconstructed.value, equals(original.value));
        expect(reconstructed.value2, equals(original.value2));
        expect(reconstructed.sourceDevice, equals(original.sourceDevice));
      });
    });

    group('Exception Handling', () {
      test('AdapterException should provide meaningful message', () {
        const message = 'Test error message';
        final exception = AdapterException(message);

        expect(exception.toString(), contains(message));
      });

      test('ValidationException should provide meaningful message', () {
        const message = 'Validation failed: field required';
        final exception = ValidationException(message);

        expect(exception.toString(), contains(message));
      });
    });

    group('Contract Validation Examples', () {
      test('valid minimal patient profile', () {
        final payload = PatientProfileUpdateRequest(
          name: 'Jane Smith',
          age: 32,
          sex: 'F',
          phone: '9123456789',
        );

        expect(payload.isValid(), isTrue);
      });

      test('valid comprehensive patient profile', () {
        final payload = PatientProfileUpdateRequest(
          externalPatientId: 'EXT-PAT-2025001',
          name: 'Rajesh Kumar Singh',
          age: 58,
          sex: 'M',
          phone: '9988776655',
          alternateMobile: '8877665544',
          dateOfBirth: '1966-12-25',
          bloodGroup: 'AB-',
          allergies: 'Aspirin, Latex',
          addressLine: '456 Hospital Lane',
          city: 'Bangalore',
          state: 'Karnataka',
          pincode: '560001',
          emergencyContact: 'Amit Singh',
          emergencyPhone: '9988776666',
          preferredLanguage: 'hi',
        );

        expect(payload.isValid(), isTrue);
      });

      test('valid appointment request', () {
        final payload = AppointmentRequestPayload(
          preferredDate: '2025-03-25',
          preferredTimeRange: '10:00-12:00',
          reasonForVisit: 'Routine checkup',
        );

        expect(payload.isValid(), isTrue);
      });

      test('valid uploaded record', () {
        final payload = UploadedRecordPayload(
          title: 'Blood Test Report',
          category: 'lab_report',
          recordDate: '2025-03-10',
          fileName: 'cbc_report.pdf',
        );

        expect(payload.isValid(), isTrue);
      });

      test('valid patient vitals', () {
        final payload = PatientVitalsPayload(
          vitalType: 'blood_pressure',
          value: 138,
          value2: 85,
          unit: 'mmHg',
          recordedAt: '2025-03-15T14:30:00Z',
          sourceDevice: 'OMRON_BP_Monitor',
        );

        expect(payload.isValid(), isTrue);
      });

      test('valid reminder event', () {
        final payload = ReminderEventPayload(
          reminderType: 'medication',
          reminderTitle: 'Take diabetes medication',
          eventType: 'acknowledged',
          eventTimestamp: '2025-03-15T08:30:00Z',
        );

        expect(payload.isValid(), isTrue);
      });
    });
  });
}
