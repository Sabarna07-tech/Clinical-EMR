import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:clinic_domain/models/contract_models.dart';
import '../services/import_adapter_service.dart';
import '../services/audit_service.dart';

/// Local Integration Simulator Screen (Phase 29)
///
/// Developer/Admin-only screen for testing the integration layer without
/// building the patient app. Allows injecting sample payloads and testing
/// the full inbound flow.
///
/// Access: Settings > Developer Tools > Integration Simulator (if enabled)
class LocalIntegrationSimulatorScreen extends StatefulWidget {
  const LocalIntegrationSimulatorScreen({super.key});

  @override
  State<LocalIntegrationSimulatorScreen> createState() =>
      _LocalIntegrationSimulatorScreenState();
}

class _LocalIntegrationSimulatorScreenState
    extends State<LocalIntegrationSimulatorScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final _importAdapter = ImportAdapterService();

  final _patientProfileController = TextEditingController();
  final _appointmentRequestController = TextEditingController();
  final _uploadedRecordController = TextEditingController();
  final _patientVitalsController = TextEditingController();
  final _reminderEventController = TextEditingController();

  String _statusMessage = '';
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _patientProfileController.dispose();
    _appointmentRequestController.dispose();
    _uploadedRecordController.dispose();
    _patientVitalsController.dispose();
    _reminderEventController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Integration Simulator'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Patient Profile'),
            Tab(text: 'Appointment'),
            Tab(text: 'Record'),
            Tab(text: 'Vitals'),
            Tab(text: 'Reminder'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPatientProfileTab(),
          _buildAppointmentTab(),
          _buildRecordTab(),
          _buildVitalsTab(),
          _buildReminderTab(),
        ],
      ),
    );
  }

  // === Patient Profile Tab ===
  Widget _buildPatientProfileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Create a patient profile update payload. The simulator will validate it and store it in the inbound queue.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildPayloadEditor(
            controller: _patientProfileController,
            label: 'Patient Profile Update JSON',
            hint: _samplePatientProfile,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _showPatientProfileForm,
                icon: const Icon(Icons.edit),
                label: const Text('Form Builder'),
              ),
              ElevatedButton.icon(
                onPressed: () => _submitPatientProfile(),
                icon: const Icon(Icons.upload),
                label: const Text('Submit'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // === Appointment Tab ===
  Widget _buildAppointmentTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Create an appointment request payload. This will be added to the appointment request inbox.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildPayloadEditor(
            controller: _appointmentRequestController,
            label: 'Appointment Request JSON',
            hint: _sampleAppointmentRequest,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _showAppointmentForm,
                icon: const Icon(Icons.edit),
                label: const Text('Form Builder'),
              ),
              ElevatedButton.icon(
                onPressed: () => _submitAppointmentRequest(),
                icon: const Icon(Icons.upload),
                label: const Text('Submit'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // === Record Tab ===
  Widget _buildRecordTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Create an uploaded record payload. This will be added to the patient records intake center.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildPayloadEditor(
            controller: _uploadedRecordController,
            label: 'Uploaded Record JSON',
            hint: _sampleUploadedRecord,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _showRecordForm,
                icon: const Icon(Icons.edit),
                label: const Text('Form Builder'),
              ),
              ElevatedButton.icon(
                onPressed: () => _submitUploadedRecord(),
                icon: const Icon(Icons.upload),
                label: const Text('Submit'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // === Vitals Tab ===
  Widget _buildVitalsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Create a patient vitals payload from a monitoring device or app. This will be added to the patient\'s vital signs log.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildPayloadEditor(
            controller: _patientVitalsController,
            label: 'Patient Vitals JSON',
            hint: _samplePatientVitals,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _showVitalsForm,
                icon: const Icon(Icons.edit),
                label: const Text('Form Builder'),
              ),
              ElevatedButton.icon(
                onPressed: () => _submitPatientVitals(),
                icon: const Icon(Icons.upload),
                label: const Text('Submit'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // === Reminder Tab ===
  Widget _buildReminderTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Create a reminder event payload from the patient app. This tracks patient acknowledgement of reminders.',
                style: TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildPayloadEditor(
            controller: _reminderEventController,
            label: 'Reminder Event JSON',
            hint: _sampleReminderEvent,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _showReminderForm,
                icon: const Icon(Icons.edit),
                label: const Text('Form Builder'),
              ),
              ElevatedButton.icon(
                onPressed: () => _submitReminderEvent(),
                icon: const Icon(Icons.upload),
                label: const Text('Submit'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // === Helpers ===

  Widget _buildPayloadEditor({
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey),
            borderRadius: BorderRadius.circular(8),
          ),
          child: TextField(
            controller: controller,
            maxLines: 12,
            decoration: InputDecoration(
              hintText: hint,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(12),
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 11),
            ),
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          ),
        ),
        const SizedBox(height: 12),
        if (_statusMessage.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _statusMessage.startsWith('✓')
                  ? Colors.green.shade50
                  : Colors.red.shade50,
              border: Border.all(
                color: _statusMessage.startsWith('✓')
                    ? Colors.green
                    : Colors.red,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  _statusMessage.startsWith('✓')
                      ? Icons.check_circle
                      : Icons.error_outline,
                  color: _statusMessage.startsWith('✓')
                      ? Colors.green
                      : Colors.red,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _statusMessage,
                    style: TextStyle(
                      fontSize: 12,
                      color: _statusMessage.startsWith('✓')
                          ? Colors.green.shade800
                          : Colors.red.shade800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
      ],
    );
  }

  // === Form Builders ===

  void _showPatientProfileForm() {
    // Placeholder - in real impl, would show a form builder
    _patientProfileController.text = _samplePatientProfile;
  }

  void _showAppointmentForm() {
    _appointmentRequestController.text = _sampleAppointmentRequest;
  }

  void _showRecordForm() {
    _uploadedRecordController.text = _sampleUploadedRecord;
  }

  void _showVitalsForm() {
    _patientVitalsController.text = _samplePatientVitals;
  }

  void _showReminderForm() {
    _reminderEventController.text = _sampleReminderEvent;
  }

  // === Submit Methods ===

  Future<void> _submitPatientProfile() async {
    await _submitPayload(
      _patientProfileController.text,
      (json) => PatientProfileUpdateRequest.fromJson(json),
    );
  }

  Future<void> _submitAppointmentRequest() async {
    await _submitPayload(
      _appointmentRequestController.text,
      (json) => AppointmentRequestPayload.fromJson(json),
    );
  }

  Future<void> _submitUploadedRecord() async {
    await _submitPayload(
      _uploadedRecordController.text,
      (json) => UploadedRecordPayload.fromJson(json),
    );
  }

  Future<void> _submitPatientVitals() async {
    await _submitPayload(
      _patientVitalsController.text,
      (json) => PatientVitalsPayload.fromJson(json),
    );
  }

  Future<void> _submitReminderEvent() async {
    await _submitPayload(
      _reminderEventController.text,
      (json) => ReminderEventPayload.fromJson(json),
    );
  }

  Future<void> _submitPayload(
    String jsonString,
    ContractPayload Function(Map<String, dynamic>) payloadFactory,
  ) async {
    setState(() {
      _statusMessage = '';
      _isLoading = true;
    });

    try {
      if (jsonString.trim().isEmpty) {
        throw Exception('Please enter a JSON payload');
      }

      final json = jsonDecode(jsonString);
      final payload = payloadFactory(json);

      // Validate
      final errors = payload.validate();
      if (errors.isNotEmpty) {
        throw Exception('Validation failed: ${errors.join(", ")}');
      }

      // Process via adapter
      final recordId = await _importAdapter.processContractPayload(
        payload: payload,
        sourceReference: 'simulator',
      );

      // Log the simulation action
      await AuditService.logAction(
        entityType: 'simulator_action',
        entityId: recordId?.toString() ?? '0',
        action: 'inject_payload',
        summary:
            'Simulator injected ${payload.payloadType} payload. Record ID: $recordId',
      );

      setState(() {
        _statusMessage =
            '✓ Payload accepted and stored! Record ID: $recordId\n\nThe payload is now in the inbound review queue.';
      });
    } catch (e) {
      setState(() {
        _statusMessage = '✗ Error: ${e.toString()}';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  // === Sample Payloads ===

  static const String _samplePatientProfile = '''{
  "externalPatientId": "PAT-SIM-001",
  "name": "Simulator Test Patient",
  "age": 35,
  "sex": "M",
  "phone": "9876543210",
  "alternateMobile": "9876543211",
  "dateOfBirth": "1990-06-15",
  "bloodGroup": "O+",
  "allergies": "Penicillin",
  "city": "Mumbai",
  "state": "Maharashtra",
  "pincode": "400001",
  "emergencyPhone": "9876543212"
}''';

  static const String _sampleAppointmentRequest = '''{
  "externalPatientId": "PAT-SIM-001",
  "preferredDate": "2025-03-25",
  "preferredTimeRange": "10:00-11:00",
  "specialty": "General Medicine",
  "reasonForVisit": "Follow-up consultation",
  "notes": "Patient has diabetes, routine checkup"
}''';

  static const String _sampleUploadedRecord = '''{
  "externalPatientId": "PAT-SIM-001",
  "title": "Blood Test Report",
  "category": "lab_report",
  "description": "Complete blood count",
  "recordDate": "2025-03-15",
  "fileName": "cbc_report.pdf",
  "fileMimeType": "application/pdf"
}''';

  static const String _samplePatientVitals = '''{
  "externalPatientId": "PAT-SIM-001",
  "vitalType": "blood_pressure",
  "value": 120,
  "value2": 80,
  "unit": "mmHg",
  "recordedAt": "2025-03-15T14:30:00Z",
  "sourceDevice": "smart_bp_monitor_v2",
  "notes": "Taken at home, patient relaxed"
}''';

  static const String _sampleReminderEvent = '''{
  "externalPatientId": "PAT-SIM-001",
  "reminderId": "REM-789",
  "reminderType": "medication",
  "reminderTitle": "Take diabetes medication",
  "eventType": "acknowledged",
  "eventTimestamp": "2025-03-15T08:30:00Z",
  "notes": "Taken with breakfast"
}''';
}
