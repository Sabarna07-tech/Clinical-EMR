import 'package:flutter/material.dart';
import '../models/patient.dart';
import '../models/patient_preferences.dart';
import '../services/database_helper.dart';
import '../services/audit_service.dart';

class EditPatientScreen extends StatefulWidget {
  final Patient patient;

  const EditPatientScreen({Key? key, required this.patient}) : super(key: key);

  @override
  State<EditPatientScreen> createState() => _EditPatientScreenState();
}

class _EditPatientScreenState extends State<EditPatientScreen> {
  final _formKey = GlobalKey<FormState>();

  // Basic fields
  late TextEditingController _nameCtrl;
  late TextEditingController _ageCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _allergiesCtrl;
  late String _selectedSex;

  // Extended fields
  late TextEditingController _alternateMobileCtrl;
  late TextEditingController _dobCtrl;
  late TextEditingController _addressLineCtrl;
  late TextEditingController _cityCtrl;
  late TextEditingController _stateCtrl;
  late TextEditingController _pincodeCtrl;
  late TextEditingController _emergencyContactCtrl;
  late TextEditingController _emergencyPhoneCtrl;
  String? _bloodGroup;
  String _preferredLanguage = 'en';
  String _profileSource = 'entered_by_doctor';

  // Preferences
  PatientPreferences? _prefs;
  String _communicationMode = 'phone';
  bool _allowReminders = true;
  bool _allowFollowUp = true;
  bool _allowReportNotifications = true;

  bool _isLoading = true;

  static const List<String> _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'];
  static const List<String> _languages = ['en', 'hi', 'bn', 'ta', 'te', 'mr', 'gu', 'kn'];
  static const Map<String, String> _languageLabels = {
    'en': 'English', 'hi': 'Hindi', 'bn': 'Bengali', 'ta': 'Tamil',
    'te': 'Telugu', 'mr': 'Marathi', 'gu': 'Gujarati', 'kn': 'Kannada',
  };

  @override
  void initState() {
    super.initState();
    final p = widget.patient;
    _nameCtrl = TextEditingController(text: p.name);
    _ageCtrl = TextEditingController(text: p.age.toString());
    _phoneCtrl = TextEditingController(text: p.phone);
    _addressCtrl = TextEditingController(text: p.address);
    _allergiesCtrl = TextEditingController(text: p.allergies);
    _selectedSex = p.sex;

    _alternateMobileCtrl = TextEditingController(text: p.alternateMobile ?? '');
    _dobCtrl = TextEditingController(text: p.dateOfBirth ?? '');
    _addressLineCtrl = TextEditingController(text: p.addressLine ?? '');
    _cityCtrl = TextEditingController(text: p.city ?? '');
    _stateCtrl = TextEditingController(text: p.state ?? '');
    _pincodeCtrl = TextEditingController(text: p.pincode ?? '');
    _emergencyContactCtrl = TextEditingController(text: p.emergencyContact ?? '');
    _emergencyPhoneCtrl = TextEditingController(text: p.emergencyPhone ?? '');
    _bloodGroup = p.bloodGroup;
    _preferredLanguage = p.preferredLanguage;
    _profileSource = p.profileSource;

    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    if (widget.patient.patientId != null) {
      _prefs = await DatabaseHelper.instance.getPatientPreferences(widget.patient.patientId!);
      if (_prefs != null) {
        _communicationMode = _prefs!.communicationMode;
        _allowReminders = _prefs!.allowReminders == 1;
        _allowFollowUp = _prefs!.allowFollowUpMessages == 1;
        _allowReportNotifications = _prefs!.allowReportNotifications == 1;
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _allergiesCtrl.dispose();
    _alternateMobileCtrl.dispose();
    _dobCtrl.dispose();
    _addressLineCtrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pincodeCtrl.dispose();
    _emergencyContactCtrl.dispose();
    _emergencyPhoneCtrl.dispose();
    super.dispose();
  }

  String? _validateIndianPhone(String? value) {
    if (value == null || value.isEmpty) return null; // optional
    final cleaned = value.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(cleaned)) {
      return 'Enter a valid 10-digit Indian mobile number';
    }
    return null;
  }

  String? _validatePincode(String? value) {
    if (value == null || value.isEmpty) return null;
    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      return 'Enter a valid 6-digit pincode';
    }
    return null;
  }

  String? _validateDOB(String? value) {
    if (value == null || value.isEmpty) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return 'Use format YYYY-MM-DD';
    if (parsed.isAfter(DateTime.now())) return 'DOB cannot be in the future';
    return null;
  }

  Future<void> _pickDOB() async {
    final initial = DateTime.tryParse(_dobCtrl.text) ?? DateTime(1990);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      _dobCtrl.text = "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final now = DateTime.now().toIso8601String();
    final updated = widget.patient.copyWith(
      name: _nameCtrl.text.trim(),
      age: int.tryParse(_ageCtrl.text.trim()) ?? widget.patient.age,
      sex: _selectedSex,
      phone: _phoneCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      allergies: _allergiesCtrl.text.trim(),
      alternateMobile: _alternateMobileCtrl.text.trim().isEmpty ? null : _alternateMobileCtrl.text.trim(),
      dateOfBirth: _dobCtrl.text.trim().isEmpty ? null : _dobCtrl.text.trim(),
      bloodGroup: _bloodGroup,
      preferredLanguage: _preferredLanguage,
      addressLine: _addressLineCtrl.text.trim().isEmpty ? null : _addressLineCtrl.text.trim(),
      city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
      state: _stateCtrl.text.trim().isEmpty ? null : _stateCtrl.text.trim(),
      pincode: _pincodeCtrl.text.trim().isEmpty ? null : _pincodeCtrl.text.trim(),
      emergencyContact: _emergencyContactCtrl.text.trim().isEmpty ? null : _emergencyContactCtrl.text.trim(),
      emergencyPhone: _emergencyPhoneCtrl.text.trim().isEmpty ? null : _emergencyPhoneCtrl.text.trim(),
      profileSource: _profileSource,
    );

    await DatabaseHelper.instance.updatePatient(updated);

    // Save preferences
    final prefs = PatientPreferences(
      id: _prefs?.id,
      patientId: widget.patient.patientId!,
      preferredLanguage: _preferredLanguage,
      communicationMode: _communicationMode,
      allowReminders: _allowReminders ? 1 : 0,
      allowFollowUpMessages: _allowFollowUp ? 1 : 0,
      allowReportNotifications: _allowReportNotifications ? 1 : 0,
      createdAt: _prefs?.createdAt ?? now,
      updatedAt: now,
    );

    if (_prefs?.id != null) {
      await DatabaseHelper.instance.updatePatientPreferences(prefs);
    } else {
      await DatabaseHelper.instance.savePatientPreferences(prefs);
    }

    await AuditService.logUpdate('patient', widget.patient.patientId!, 'Updated extended patient profile');

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Patient profile saved')));
      Navigator.pop(context, true);
    }
  }

  Widget _sectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: Colors.teal, size: 20),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.teal)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit Patient')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Patient'),
        actions: [
          IconButton(icon: const Icon(Icons.save), onPressed: _save, tooltip: 'Save'),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // === BASIC INFO ===
              _sectionHeader('Basic Information', Icons.person),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name *', border: OutlineInputBorder()),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _ageCtrl,
                      decoration: const InputDecoration(labelText: 'Age *', border: OutlineInputBorder()),
                      keyboardType: TextInputType.number,
                      validator: (v) => (v == null || int.tryParse(v) == null) ? 'Enter valid age' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedSex,
                      decoration: const InputDecoration(labelText: 'Sex', border: OutlineInputBorder()),
                      items: ['Male', 'Female', 'Other'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                      onChanged: (v) => setState(() => _selectedSex = v ?? 'Male'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone *', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Phone is required';
                  return _validateIndianPhone(v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressCtrl,
                decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder()),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _allergiesCtrl,
                decoration: const InputDecoration(labelText: 'Allergies', border: OutlineInputBorder()),
              ),

              // === DEMOGRAPHICS ===
              _sectionHeader('Demographics', Icons.badge),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _dobCtrl,
                      decoration: InputDecoration(
                        labelText: 'Date of Birth',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(icon: const Icon(Icons.calendar_today), onPressed: _pickDOB),
                      ),
                      validator: _validateDOB,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _bloodGroup,
                      decoration: const InputDecoration(labelText: 'Blood Group', border: OutlineInputBorder()),
                      items: [
                        const DropdownMenuItem<String>(value: null, child: Text('Not set')),
                        ..._bloodGroups.map((bg) => DropdownMenuItem(value: bg, child: Text(bg))),
                      ],
                      onChanged: (v) => setState(() => _bloodGroup = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _preferredLanguage,
                decoration: const InputDecoration(labelText: 'Preferred Language', border: OutlineInputBorder()),
                items: _languages.map((l) => DropdownMenuItem(value: l, child: Text(_languageLabels[l] ?? l))).toList(),
                onChanged: (v) => setState(() => _preferredLanguage = v ?? 'en'),
              ),

              // === CONTACT ===
              _sectionHeader('Contact Details', Icons.phone),
              TextFormField(
                controller: _alternateMobileCtrl,
                decoration: const InputDecoration(labelText: 'Alternate Mobile', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
                validator: _validateIndianPhone,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _addressLineCtrl,
                decoration: const InputDecoration(labelText: 'Address Line', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _cityCtrl,
                      decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _stateCtrl,
                      decoration: const InputDecoration(labelText: 'State', border: OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pincodeCtrl,
                decoration: const InputDecoration(labelText: 'Pincode', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
                validator: _validatePincode,
              ),

              // === EMERGENCY ===
              _sectionHeader('Emergency Contact', Icons.emergency),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _emergencyContactCtrl,
                      decoration: const InputDecoration(labelText: 'Contact Name', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _emergencyPhoneCtrl,
                      decoration: const InputDecoration(labelText: 'Contact Phone', border: OutlineInputBorder()),
                      keyboardType: TextInputType.phone,
                      validator: _validateIndianPhone,
                    ),
                  ),
                ],
              ),

              // === COMMUNICATION PREFERENCES ===
              _sectionHeader('Communication Preferences', Icons.message),
              DropdownButtonFormField<String>(
                value: _communicationMode,
                decoration: const InputDecoration(labelText: 'Communication Mode', border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'phone', child: Text('Phone Call')),
                  DropdownMenuItem(value: 'sms', child: Text('SMS')),
                  DropdownMenuItem(value: 'whatsapp_future', child: Text('WhatsApp (future)')),
                  DropdownMenuItem(value: 'email_future', child: Text('Email (future)')),
                  DropdownMenuItem(value: 'app_future', child: Text('In-App (future)')),
                ],
                onChanged: (v) => setState(() => _communicationMode = v ?? 'phone'),
              ),
              SwitchListTile(
                title: const Text('Allow Reminders'),
                value: _allowReminders,
                onChanged: (v) => setState(() => _allowReminders = v),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                title: const Text('Allow Follow-up Messages'),
                value: _allowFollowUp,
                onChanged: (v) => setState(() => _allowFollowUp = v),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                title: const Text('Allow Report Notifications'),
                value: _allowReportNotifications,
                onChanged: (v) => setState(() => _allowReportNotifications = v),
                contentPadding: EdgeInsets.zero,
              ),

              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text('Save Patient Profile'),
                style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
