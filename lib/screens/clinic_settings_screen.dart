import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../services/settings_service.dart';

class ClinicSettingsScreen extends StatefulWidget {
  const ClinicSettingsScreen({Key? key}) : super(key: key);

  @override
  State<ClinicSettingsScreen> createState() => _ClinicSettingsScreenState();
}

class _ClinicSettingsScreenState extends State<ClinicSettingsScreen> {
  final _formKey = GlobalKey<FormState>();

  // Profile Controllers
  final _clinicNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _doctorNameCtrl = TextEditingController();
  final _qualificationCtrl = TextEditingController();
  final _regNumberCtrl = TextEditingController();
  final _footerTextCtrl = TextEditingController();
  final _followUpNoteCtrl = TextEditingController();

  String? _signaturePath;
  String? _logoPath;

  // Print Config State
  bool _showPatientId = true;
  bool _showDate = true;
  bool _showAge = true;
  bool _showSex = true;
  bool _showContact = false;
  bool _showGenericName = true;
  bool _showInstructions = true;
  bool _showSignature = true;
  int _printTemplate = 1;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final profile = await SettingsService.getClinicProfile();
    final printConfig = await SettingsService.getPrintConfig();

    setState(() {
      _clinicNameCtrl.text = profile['clinic_name']!;
      _addressCtrl.text = profile['clinic_address']!;
      _phoneCtrl.text = profile['clinic_phone']!;
      _doctorNameCtrl.text = profile['doctor_name']!;
      _qualificationCtrl.text = profile['qualification']!;
      _regNumberCtrl.text = profile['reg_number']!;
      _footerTextCtrl.text = profile['footer_text']!;
      _followUpNoteCtrl.text = profile['follow_up_note']!;
      
      _signaturePath = profile['signature_path']!.isEmpty ? null : profile['signature_path'];
      _logoPath = profile['logo_path']!.isEmpty ? null : profile['logo_path'];

      _showPatientId = printConfig['show_patient_id'];
      _showDate = printConfig['show_date'];
      _showAge = printConfig['show_age'];
      _showSex = printConfig['show_sex'];
      _showContact = printConfig['show_contact'];
      _showGenericName = printConfig['show_generic_name'];
      _showInstructions = printConfig['show_instructions'];
      _showSignature = printConfig['show_signature'];
      _printTemplate = printConfig['print_template'];

      _isLoading = false;
    });
  }

  Future<void> _pickImage(bool isLogo) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);

    if (pickedFile != null) {
      // Save to internal app directory so it safely backs up
      final appDocDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory(p.join(appDocDir.path, 'clinic_settings_images'));
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }

      final extension = p.extension(pickedFile.path);
      final filename = '${isLogo ? 'logo' : 'signature'}_${DateTime.now().millisecondsSinceEpoch}$extension';
      final newPath = p.join(imagesDir.path, filename);

      await File(pickedFile.path).copy(newPath);

      setState(() {
        if (isLogo) {
          _logoPath = newPath;
        } else {
          _signaturePath = newPath;
        }
      });
    }
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;

    // Save Profile
    await SettingsService.setClinicProfile(
      clinicName: _clinicNameCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      doctorName: _doctorNameCtrl.text.trim(),
      qualification: _qualificationCtrl.text.trim(),
      regNumber: _regNumberCtrl.text.trim(),
      footerText: _footerTextCtrl.text.trim(),
      followUpNote: _followUpNoteCtrl.text.trim(),
      signaturePath: _signaturePath ?? '',
      logoPath: _logoPath ?? '',
    );

    // Save Print Config
    await SettingsService.setPrintConfig(
      showPatientId: _showPatientId,
      showDate: _showDate,
      showAge: _showAge,
      showSex: _showSex,
      showContact: _showContact,
      showGenericName: _showGenericName,
      showInstructions: _showInstructions,
      showSignature: _showSignature,
      printTemplate: _printTemplate,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved successfully!')),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinic Settings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _saveSettings,
            tooltip: 'Save Settings',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSectionHeader('Doctor Profile', Icons.person),
                    _buildTextField(_doctorNameCtrl, 'Doctor Name', true),
                    _buildTextField(_qualificationCtrl, 'Qualifications (e.g., MBBS, MD)', false),
                    _buildTextField(_regNumberCtrl, 'Registration Number', false),
                    _buildImagePicker('Signature', _signaturePath, () => _pickImage(false)),
                    
                    const SizedBox(height: 24),
                    _buildSectionHeader('Clinic Profile', Icons.local_hospital),
                    _buildTextField(_clinicNameCtrl, 'Clinic Name (Required)', true),
                    _buildTextField(_addressCtrl, 'Clinic Address', false, maxLines: 2),
                    _buildTextField(_phoneCtrl, 'Contact Phone Number', false, keyboardType: TextInputType.phone),
                    _buildImagePicker('Clinic Logo', _logoPath, () => _pickImage(true)),

                    const SizedBox(height: 24),
                    _buildSectionHeader('Prescription Customization', Icons.print),
                    _buildTextField(_footerTextCtrl, 'Default Footer Text', false, maxLines: 2),
                    _buildTextField(_followUpNoteCtrl, 'Default Follow-up Note', false, maxLines: 2),
                    
                    const SizedBox(height: 16),
                    const Text('Print Layout Template', style: TextStyle(fontWeight: FontWeight.bold)),
                    DropdownButton<int>(
                      isExpanded: true,
                      value: _printTemplate,
                      items: const [
                        DropdownMenuItem(value: 0, child: Text("Minimal (Basic Fields)")),
                        DropdownMenuItem(value: 1, child: Text("Detailed (Includes Patient Info)")),
                        DropdownMenuItem(value: 2, child: Text("Letterhead (Leaves space at top for pre-printed paper)")),
                      ],
                      onChanged: (val) {
                        setState(() => _printTemplate = val!);
                      },
                    ),

                    const SizedBox(height: 16),
                    const Text('Include on Prescription:', style: TextStyle(fontWeight: FontWeight.bold)),
                    _buildSwitch('Patient ID', _showPatientId, (v) => setState(() => _showPatientId = v)),
                    _buildSwitch('Date', _showDate, (v) => setState(() => _showDate = v)),
                    _buildSwitch('Age', _showAge, (v) => setState(() => _showAge = v)),
                    _buildSwitch('Sex', _showSex, (v) => setState(() => _showSex = v)),
                    _buildSwitch('Patient Contact', _showContact, (v) => setState(() => _showContact = v)),
                    _buildSwitch('Generic Name', _showGenericName, (v) => setState(() => _showGenericName = v)),
                    _buildSwitch('Medicine Instructions', _showInstructions, (v) => setState(() => _showInstructions = v)),
                    _buildSwitch('Doctor Signature', _showSignature, (v) => setState(() => _showSignature = v)),
                    
                    const SizedBox(height: 40),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                      onPressed: _saveSettings,
                      child: const Text('Save Configure Settings', style: TextStyle(fontSize: 16)),
                    )
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Icon(icon, color: Colors.teal),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.teal)),
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, bool isRequired, {int maxLines = 1, TextInputType keyboardType = TextInputType.text}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
        validator: isRequired ? (value) => (value == null || value.isEmpty) ? 'This field is required' : null : null,
      ),
    );
  }

  Widget _buildSwitch(String title, bool value, Function(bool) onChanged) {
    return SwitchListTile(
      title: Text(title),
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildImagePicker(String label, String? currentPath, VoidCallback onPick) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w500))),
          if (currentPath != null && currentPath.isNotEmpty) 
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Image.file(File(currentPath), height: 40, width: 40),
            ),
          OutlinedButton.icon(
            onPressed: onPick, 
            icon: const Icon(Icons.image), 
            label: Text(currentPath == null ? 'Select Image' : 'Change')
          )
        ],
      ),
    );
  }
}
