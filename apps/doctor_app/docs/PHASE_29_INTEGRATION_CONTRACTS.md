# Phase 29: Integration Contracts and Local Simulator

## Overview

Phase 29 establishes a **contract-first local integration layer** that allows a future patient app or external backend to communicate with the Clinical EMR doctor platform. This phase implements the data contracts, validation, adapter logic, and a developer simulator without requiring any networking code upfront.

The architecture follows these principles:

- **Contract-first design**: All inbound payloads must match defined contract models
- **Validation before insertion**: No unvalidated data enters the system
- **Audit trail**: Every import action is logged
- **Review queues**: Humans review inbound data before promoting to real system entities
- **Developer testability**: Local simulator allows testing without building the patient app

## Key Components

### 1. Contract Models (`lib/models/contract_models.dart`)

Five contract payloads enable the integration:

#### PatientProfileUpdateRequest

Accepts patient profile data from patient app or external EHR.

```json
{
  "externalPatientId": "PAT-12345",
  "name": "John Doe",
  "age": 45,
  "sex": "M",
  "phone": "9876543210",
  "dateOfBirth": "1979-06-15",
  "bloodGroup": "O+",
  "allergies": "Penicillin, Shellfish",
  "addressLine": "123 Main Street",
  "city": "Mumbai",
  "state": "Maharashtra",
  "pincode": "400001",
  "emergencyPhone": "9876543211"
}
```

**Validation**: Requires name, age (0-150), sex (M/F/O), phone

#### AppointmentRequestPayload

Appointment requests from patient app.

```json
{
  "externalPatientId": "PAT-12345",
  "preferredDate": "2025-03-25",
  "preferredTimeRange": "10:00-12:00",
  "specialty": "General Medicine",
  "reasonForVisit": "Routine checkup",
  "notes": "Patient has diabetes"
}
```

**Validation**: Requires preferredDate (YYYY-MM-DD), preferredTimeRange (HH:MM-HH:MM), reasonForVisit

#### UploadedRecordPayload

Medical records/documents from patient app.

```json
{
  "externalPatientId": "PAT-12345",
  "title": "Blood Test Report",
  "category": "lab_report",
  "description": "Complete blood count",
  "recordDate": "2025-03-15",
  "fileName": "cbc_report.pdf",
  "fileBase64": "..."
}
```

**Validation**: Requires title, category, recordDate, fileName

#### PatientVitalsPayload

Vital signs from monitoring devices or patient app.

```json
{
  "externalPatientId": "PAT-12345",
  "vitalType": "blood_pressure",
  "value": 120,
  "value2": 80,
  "unit": "mmHg",
  "recordedAt": "2025-03-15T14:30:00Z",
  "sourceDevice": "smart_bp_monitor_v2"
}
```

**Validation**: Requires vitalType, value, unit, recordedAt (ISO-8601)

Supported vital types: weight, height, blood_pressure, pulse, temperature, spo2, blood_glucose

#### ReminderEventPayload

Reminder acknowledgements from patient app.

```json
{
  "externalPatientId": "PAT-12345",
  "reminderId": "REM-789",
  "reminderType": "medication",
  "reminderTitle": "Take diabetes medication",
  "eventType": "acknowledged",
  "eventTimestamp": "2025-03-15T08:30:00Z",
  "notes": "Taken with breakfast"
}
```

**Validation**: Requires reminderType, reminderTitle, eventType (acknowledged|snoozed|dismissed|in_progress|completed), eventTimestamp

### 2. Import Adapter Service (`lib/services/import_adapter_service.dart`)

The `ImportAdapterService` is the core integration engine:

```dart
final adapter = ImportAdapterService();

// Process a contract payload
try {
  final payload = PatientProfileUpdateRequest.fromJson(jsonData);
  final recordId = await adapter.processContractPayload(payload: payload);
} catch (e) {
  if (e is ValidationException) {
    // Handle validation error
  } else if (e is AdapterException) {
    // Handle processing error
  }
}
```

**Key methods:**

- `processContractPayload()` - Validate and store payload in inbound queue
- `acceptPatientProfileUpdate()` - Promote profile update to real patient record
- `acceptPatientVital()` - Promote vital to patient vitals log
- `linkInboundRecordToPatient()` - Link unlinked inbound record to patient
- `rejectInboundRecord()` - Reject inbound record with reason

**Processing flow:**

1. Validate payload using `ContractPayload.validate()`
2. Extract linked patient ID (from external ID or phone lookup)
3. Store in appropriate inbound table (patient_profile_updates, patient_requests, inbound_records, inbound_vitals, communication_events)
4. Log action to audit_log
5. Return record ID

### 3. Local Simulator Screen (`lib/screens/local_integration_simulator_screen.dart`)

Developer/admin-only screen for testing integration without building patient app.

**Access**: Settings > Developer Tools > Integration Simulator

**Features:**

- 5 tabs (Patient Profile, Appointment, Record, Vitals, Reminder)
- JSON payload editor in each tab
- Form builders to populate sample data
- Validation before submission
- Status feedback (success/error)
- Audit logging of all simulator actions

**Sample payloads** pre-loaded in each tab for quick testing.

### 4. Validation & Error Handling

All payloads validate before insertion:

```dart
final payload = PatientProfileUpdateRequest(...);
final errors = payload.validate(); // Returns List<String>

if (payload.isValid()) {
  // Safe to process
}
```

**Exception types:**

- `ValidationException` - Payload failed validation
- `AdapterException` - Processing error (e.g., can't link to patient)

### 5. Audit Logging

Every simulator action is audit-logged:

```text
entity_type: "simulator_action"
action: "inject_payload"
summary: "Simulator injected patient_profile_update payload. Record ID: 42"

entity_type: "patient_profile_update"
action: "create"
summary: "Ingested patient profile update via contract interface. Linked to patient 15"

entity_type: "patient_profile_update"
action: "accept"
summary: "Accepted patient profile update and merged with patient 15"
```

## Database Schema

### Inbound Tables

All inbound queues follow a standard schema:

```
id INTEGER PRIMARY KEY
patient_id INTEGER (nullable if not linked)
external_reference TEXT (e.g., PAT-12345)
payload_json TEXT (full contract payload as JSON)
source_type TEXT ('patient_app')
review_status TEXT ('pending'|'accepted'|'rejected'|'archived')
reviewed_by TEXT (null or reviewer ID)
category TEXT (classification for UI)
title TEXT (human-readable name)
created_at TEXT (ISO-8601)
updated_at TEXT
is_deleted INTEGER (0 or 1)
tags TEXT (JSON array)
report_date TEXT (if record-based)
file_path TEXT (if file-based)
extracted_summary TEXT (if applicable)
```

**Tables:**

- `patient_profile_updates` - Inbound patient profile changes
- `patient_requests` - Appointment requests
- `inbound_records` - Uploaded documents/reports
- `inbound_vitals` - Vital signs logs
- `communication_events` - Reminder events and patient communications

## Integration Workflow

### From Contract to System

1. **Contract arrives** → `PatientProfileUpdateRequest.fromJson(json)`
2. **Validate** → `request.validate()` (must be empty list)
3. **Deserialize** → Extract patient phone/ID for linking
4. **Find patient** → Look up by external ID or phone
5. **Store inbound** → Insert into patient_profile_updates table
6. **Log entry** → Add audit log entry
7. **Return record ID** → `recordId` for UI reference

### Doctor Review & Acceptance

1. **View inbound queue** → Record Intake Center / Appointment Request Inbox
2. **Review payload** → Doctor examines data
3. **Accept/Reject** → Call `adapter.acceptPatientProfileUpdate(recordId)` or `adapter.rejectInboundRecord(...)`
4. **If accept** → Creates/updates real patient record
5. **Audit trail** → Complete audit log of action and outcome

## Usage Examples

### Example 1: Ingest Patient Profile via Simulator

1. Go to Settings > Developer Tools > Integration Simulator
2. Click "Patient Profile" tab
3. Click "Form Builder" to load sample
4. Modify JSON as needed
5. Click "Submit"
6. See status: "✓ Payload accepted and stored! Record ID: 42"
7. Go to Patient Details screen to find the linked inbound record
8. Review and accept the profile update

### Example 2: Process Appointment Request Programmatically

```dart
final payload = AppointmentRequestPayload(
  preferredDate: '2025-03-25',
  preferredTimeRange: '10:00-12:00',
  reasonForVisit: 'Routine checkup',
);

final adapter = ImportAdapterService();
try {
  final recordId = await adapter.processContractPayload(payload: payload);
  print('Appointment request ingested as record $recordId');
} catch (e) {
  print('Error: $e');
}
```

### Example 3: Accept and Link Patient Vitals

```dart
final inboundId = 42; // From UI list
final patientId = 15; // User selected this patient

// Link the record to patient
await adapter.linkInboundRecordToPatient(
  tableName: 'inbound_vitals',
  recordId: inboundId,
  patientId: patientId,
);

// Accept and create real vital record
await adapter.acceptPatientVital(inboundId);
```

## Testing

Two test suites validate the implementation:

### Unit Tests: `test/models/contract_models_test.dart`

- Contract model creation and serialization
- Validation logic for each payload type
- Factory pattern for payload creation
- Error handling

Run: `flutter test test/models/contract_models_test.dart`

### Integration Tests: `test/services/import_adapter_service_test.dart`

- Payload validation exceptions
- Factory payload type detection
- Serialization round-trips
- Exception messages
- All five contract types

Run: `flutter test test/services/import_adapter_service_test.dart`

### Widget Tests: `test/screens/local_integration_simulator_screen_test.dart`

- Tab rendering
- Tab switching
- JSON editor interaction
- Button functionality
- Sample payload loading

Run: `flutter test test/screens/local_integration_simulator_screen_test.dart`

### Run All Tests

```bash
flutter test test/models/contract_models_test.dart \
             test/services/import_adapter_service_test.dart \
             test/screens/local_integration_simulator_screen_test.dart
```

## Sample Fixtures

Comprehensive test fixtures are provided in `assets/fixtures/contract_payloads.json`:

- 3 patient profile examples (new, minimal, comprehensive)
- 4 appointment request examples
- 4 uploaded record examples
- 6 vital signs examples
- 5 reminder event examples

Each fixture includes:

- ID for reference
- Name and description
- Complete JSON payload
- Ready to copy/paste into simulator

Use these to test various scenarios without building real patient data.

## Future Extensions

When the patient app or backend is ready:

1. **Remove mock imports** → Replace simulator with real API calls
2. **Add authentication** → Verify sender credentials
3. **Add network layer** → HTTP/WebSocket receivers
4. **Add sync queue** → Outbound sync for acceptance/rejection
5. **Add retry logic** → Handle failed submissions
6. **Add rate limiting** → Prevent payload flooding

The contract layer is **complete and stable** - no changes needed for networking additions.

## Phase 29 Deliverables Checklist

- ✅ Contract Models (5 DTOs with validation)
- ✅ Import Adapter Service (payload processing)
- ✅ Local Simulator Screen (developer UI)
- ✅ Payload Validation (integrated in contracts)
- ✅ Audit Logging (all actions logged)
- ✅ Sample Fixtures (30+ test payloads)
- ✅ Unit Tests (contract models)
- ✅ Integration Tests (adapter service)
- ✅ Widget Tests (simulator screen)
- ✅ Settings Navigation (simulator access)

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                    Future Patient App / Backend                 │
│                                                                 │
│  Generates Contract Payloads (JSON)                            │
└────────────────────────────┬────────────────────────────────────┘
                             │
                [Contract Models Layer]
                             │
        ┌───────────────────────────────────────┐
        │  PatientProfileUpdateRequest          │
        │  AppointmentRequestPayload            │
        │  UploadedRecordPayload                │
        │  PatientVitalsPayload                 │
        │  ReminderEventPayload                 │
        └─────────────────┬─────────────────────┘
                          │
                   [Validation Layer]
                          │
        ┌─────────────────────────────────────┐
        │  ContractPayload.validate()         │
        │  - Type checking                    │
        │  - Required fields                  │
        │  - Format validation                │
        │  - Range validation                 │
        └─────────────────┬─────────────────────┘
                          │
              [Import Adapter Service]
                          │
        ┌─────────────────────────────────────┐
        │  processContractPayload()           │
        │  - Find/link patient                │
        │  - Store in inbound queue           │
        │  - Audit log                        │
        └─────────────────┬─────────────────────┘
                          │
            [Inbound Review Queues]
                          │
        ┌───────────────────────────────────────────┐
        │  patient_profile_updates   (pending)      │
        │  patient_requests          (pending)      │
        │  inbound_records           (pending)      │
        │  inbound_vitals            (pending)      │
        │  communication_events      (pending)      │
        └─────────────────┬───────────────────────┬─┘
                          │                       │
                 [Doctor UI Review]         [Audit Log]
                          │
        ┌─────────────────────────────────────┐
        │  Accept → Create Real Records       │
        │  Reject → Archive with reason       │
        └─────────────────────────────────────┘
```

## Developer Notes

1. **No networking yet** - All imports are local/simulator only
2. **Extensible design** - Adding new payload types requires:
   - New `ContractPayload` subclass
   - New processing method in `ImportAdapterService`
   - New inbound table if needed
   - New test fixtures
3. **Patient linking** - Currently uses phone number lookup; extend to support:
   - External patient ID mapping
   - Multi-clinic matching
   - Fuzzy matching for error recovery
4. **Validation strategy** - Contracts validate before insert; business rules enforce after acceptance

## Related Files

- Models: `lib/models/contract_models.dart`
- Services: `lib/services/import_adapter_service.dart`
- Screens: `lib/screens/local_integration_simulator_screen.dart`
- Fixtures: `assets/fixtures/contract_payloads.json`
- Tests: `test/models/contract_models_test.dart`, `test/services/import_adapter_service_test.dart`, `test/screens/local_integration_simulator_screen_test.dart`
- Integrations: `lib/screens/clinic_settings_screen.dart` (access point)

## Phase Timeline

- **Phase 29** (Current): Contract layer and local simulator ✅
- **Phase 30** (Next): Network layer and API integration
- **Phase 31**: Patient app synchronization
- **Phase 32**: Background sync and conflict resolution
