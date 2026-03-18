# Phase 29 Quick Reference

## Quick Start

### 1. Access the Simulator

```
Settings → Developer Tools → Integration Simulator
```

### 2. Test a Payload

1. Select tab (Patient Profile, Appointment, Record, Vitals, or Reminder)
2. Click "Form Builder" to load sample
3. Edit JSON as needed
4. Click "Submit"
5. Check status message

### 3. API Quick Calls

```dart
import 'services/import_adapter_service.dart';
import 'models/contract_models.dart';

final adapter = ImportAdapterService();

// Create and process a payload
final payload = PatientProfileUpdateRequest(
  name: 'John Doe',
  age: 45,
  sex: 'M',
  phone: '9876543210',
);

final recordId = await adapter.processContractPayload(payload: payload);
```

## Contract Models CheatSheet

### PatientProfileUpdateRequest

```dart
PatientProfileUpdateRequest(
  externalPatientId: 'PAT-123',      // Optional
  name: 'John Doe',                  // Required
  age: 45,                           // Required (0-150)
  sex: 'M',                          // Required (M|F|O)
  phone: '9876543210',               // Required
  alternateMobile: '8765432109',     // Optional
  dateOfBirth: '1979-06-15',         // Optional (YYYY-MM-DD)
  bloodGroup: 'O+',                  // Optional
  allergies: 'Penicillin, Latex',    // Optional
  addressLine: '123 Main St',        // Optional
  city: 'Mumbai',                    // Optional
  state: 'Maharashtra',              // Optional
  pincode: '400001',                 // Optional
  emergencyContact: 'Jane Doe',      // Optional
  emergencyPhone: '9876543211',      // Optional
  preferredLanguage: 'en',           // Optional
)
```

### AppointmentRequestPayload

```dart
AppointmentRequestPayload(
  externalPatientId: 'PAT-123',      // Optional
  preferredDate: '2025-03-25',       // Required (YYYY-MM-DD)
  preferredTimeRange: '10:00-12:00', // Required (HH:MM-HH:MM)
  specialty: 'General Medicine',     // Optional
  reasonForVisit: 'Checkup',         // Required
  notes: 'Has diabetes',             // Optional
)
```

### UploadedRecordPayload

```dart
UploadedRecordPayload(
  externalPatientId: 'PAT-123',      // Optional
  title: 'Blood Test Report',        // Required
  category: 'lab_report',            // Required
  description: 'CBC test',           // Optional
  recordDate: '2025-03-15',          // Required (YYYY-MM-DD)
  fileName: 'cbc.pdf',               // Required
  fileBase64: '...',                 // Optional
  fileMimeType: 'application/pdf',   // Optional
)
```

**Categories**: lab_report, imaging, prescription, pathology, other

### PatientVitalsPayload

```dart
PatientVitalsPayload(
  externalPatientId: 'PAT-123',      // Optional
  vitalType: 'blood_pressure',       // Required
  value: 120,                        // Required
  value2: 80,                        // Optional (for systolic/diastolic)
  unit: 'mmHg',                      // Required
  recordedAt: '2025-03-15T14:30:00Z', // Required (ISO-8601)
  sourceDevice: 'OMRON_BP_Monitor',  // Optional
  notes: 'Patient relaxed',          // Optional
)
```

**Vital Types**: weight, height, blood_pressure, pulse, temperature, spo2, blood_glucose

### ReminderEventPayload

```dart
ReminderEventPayload(
  externalPatientId: 'PAT-123',      // Optional
  reminderId: 'REM-789',             // Optional
  reminderType: 'medication',        // Required
  reminderTitle: 'Take meds',        // Required
  eventType: 'acknowledged',         // Required
  eventTimestamp: '2025-03-15T08:30:00Z', // Required (ISO-8601)
  notes: 'Taken with food',          // Optional
)
```

**Event Types**: acknowledged, snoozed, dismissed, in_progress, completed

## Validation Reference

### PatientProfileUpdateRequest Validation

- ✅ name: non-empty string
- ✅ age: integer between 0 and 150
- ✅ sex: single character (M, F, or O)
- ✅ phone: non-empty string

### AppointmentRequestPayload Validation

- ✅ preferredDate: valid ISO date (YYYY-MM-DD)
- ✅ preferredTimeRange: valid time format (HH:MM-HH:MM)
- ✅ reasonForVisit: non-empty string

### UploadedRecordPayload Validation

- ✅ title: non-empty string
- ✅ category: non-empty string
- ✅ recordDate: valid ISO date (YYYY-MM-DD)
- ✅ fileName: non-empty string

### PatientVitalsPayload Validation

- ✅ vitalType: non-empty string
- ✅ value: numeric (can be negative for temperature)
- ✅ unit: non-empty string
- ✅ recordedAt: valid ISO datetime (YYYY-MM-DDTHH:MM:SSZ)

### ReminderEventPayload Validation

- ✅ reminderType: non-empty string
- ✅ reminderTitle: non-empty string
- ✅ eventType: one of (acknowledged, snoozed, dismissed, in_progress, completed)
- ✅ eventTimestamp: valid ISO datetime

## Error Handling

### ValidationException

```dart
try {
  final payload = AppointmentRequestPayload(
    preferredDate: 'invalid',
    preferredTimeRange: '10:00-12:00',
    reasonForVisit: 'Checkup',
  );
  await adapter.processContractPayload(payload: payload);
} on ValidationException catch (e) {
  print(e.message); // "Validation failed: preferredDate must be YYYY-MM-DD"
}
```

### AdapterException

```dart
try {
  final payload = PatientVitalsPayload(/*...*/);
  await adapter.processContractPayload(payload: payload);
} on AdapterException catch (e) {
  print(e.message); // "Cannot process vitals without linked patient"
}
```

## JSON Serialization

### From JSON string

```dart
import 'dart:convert';

final jsonString = '{"name": "John", "age": 45, "sex": "M", "phone": "9876543210"}';
final jsonMap = jsonDecode(jsonString);
final payload = PatientProfileUpdateRequest.fromJson(jsonMap);
```

### To JSON string

```dart
final payload = PatientProfileUpdateRequest(...);
final jsonMap = payload.toJson();
final jsonString = jsonEncode(jsonMap);
```

### Use Factory

```dart
final jsonMap = {
  'payloadType': 'patient_profile_update',
  'name': 'John Doe',
  ...
};

final payload = ContractPayloadFactory.fromJson(jsonMap);
// Returns: PatientProfileUpdateRequest or null if type unknown
```

## Database Schema Lookup

### Inbound Tables

| Table                     | Purpose              | Status Field                  |
| ------------------------- | -------------------- | ----------------------------- |
| `patient_profile_updates` | Patient info changes | review_status                 |
| `patient_requests`        | Appointment requests | review_status                 |
| `inbound_records`         | Uploaded documents   | review_status                 |
| `inbound_vitals`          | Vital signs logs     | review_status                 |
| `communication_events`    | Reminder events      | review_status -> acknowledged |

### Review Status Values

- `pending` - Awaiting doctor review
- `accepted` - Approved and promoted to real record
- `rejected` - Doctor rejected
- `archived` - Old/dismissed record
- `acknowledged` - Reminder was seen by patient

## Audit Log Queries

All simulator and adapter actions are logged:

```sql
SELECT * FROM audit_log
WHERE entity_type IN (
  'simulator_action',
  'patient_profile_update',
  'appointment_request',
  'inbound_record',
  'inbound_vitals',
  'reminder_event'
)
ORDER BY timestamp DESC;
```

## Sample Fixture Reference

**File**: `assets/fixtures/contract_payloads.json`

Contains 25+ pre-built test payloads:

- Patient profiles (3 examples)
- Appointment requests (4 examples)
- Records (4 examples)
- Vitals (6 examples)
- Reminders (5 examples)

## Common Tasks

### Link Inbound Record to Patient

```dart
await adapter.linkInboundRecordToPatient(
  tableName: 'inbound_vitals',
  recordId: 42,
  patientId: 15,
);
```

### Accept Patient Profile Update

```dart
final patientId = await adapter.acceptPatientProfileUpdate(recordId: 42);
```

### Accept Patient Vital

```dart
final vitalId = await adapter.acceptPatientVital(recordId: 42);
```

### Reject Inbound Record

```dart
await adapter.rejectInboundRecord(
  tableName: 'patient_requests',
  recordId: 42,
  rejectionReason: 'Duplicate request',
);
```

## Testing Checklist

Before deployment:

- [ ] All contract models validate correctly
- [ ] Simulator screen loads and accepts payloads
- [ ] Audit logs record all actions
- [ ] Patient linking works (by phone)
- [ ] Error messages are user-friendly
- [ ] Sample fixtures load in simulator
- [ ] Tests pass: `flutter test`

## Debugging Tips

1. **Check console output**: Validation errors print to console
2. **View audit logs**: `sqlite3 clinic_emr.db "SELECT * FROM audit_log"`
3. **Inspect inbound tables**:
   ```sql
   SELECT id, review_status, payload_json FROM patient_profile_updates LIMIT 5;
   ```
4. **Test individual models**:
   ```dart
   final p = PatientProfileUpdateRequest(...);
   print(p.validate()); // See all errors
   print(p.payloadType); // Confirm type
   ```

## File Locations

- **Models**: `lib/models/contract_models.dart`
- **Service**: `lib/services/import_adapter_service.dart`
- **UI**: `lib/screens/local_integration_simulator_screen.dart`
- **Tests**: `test/models/contract_models_test.dart`, `test/services/import_adapter_service_test.dart`, `test/screens/local_integration_simulator_screen_test.dart`
- **Fixtures**: `assets/fixtures/contract_payloads.json`
- **Docs**: `docs/PHASE_29_INTEGRATION_CONTRACTS.md` (this file)

## Version Info

- **Phase**: 29
- **Contract Version**: 1.0
- **Database Version**: 18+
- **Dart**: 3.0+
- **Flutter**: 3.0+

## Next Steps

1. ✅ Implement Phase 29 (contract layer) - **DONE**
2. 🔄 Phase 30: Network layer (HTTP API receivers)
3. 🔄 Phase 31: Patient app synchronization
4. 🔄 Phase 32: Conflict resolution and background sync
