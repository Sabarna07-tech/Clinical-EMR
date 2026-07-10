import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../services/settings_service.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/clinic.dart';
import 'package:clinic_domain/models/specialization_master.dart';
import '../services/audit_service.dart';
import '../services/clinic_provider.dart';
import 'package:provider/provider.dart';
import '../screens/doctor_discoverability_screen.dart';
import '../screens/slot_management_screen.dart';
import '../screens/local_integration_simulator_screen.dart';
import 'package:clinic_ui_widgets/gallery/component_gallery_screen.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class ClinicSettingsScreen extends StatefulWidget {
  const ClinicSettingsScreen({super.key});

  @override
  State<ClinicSettingsScreen> createState() => _ClinicSettingsScreenState();
}

class _ClinicSettingsScreenState extends State<ClinicSettingsScreen> {
  final _formKey = GlobalKey<FormState>();

  Doctor? _doctor;
  Clinic? _clinic;

  // Doctor Profile Controllers
  final _doctorNameCtrl = TextEditingController();
  final _qualificationCtrl = TextEditingController();
  final _regNumberCtrl = TextEditingController();
  final _docPhoneCtrl = TextEditingController();
  final _docEmailCtrl = TextEditingController();
  String _specializationCode = 'gen_med';
  String _customSpecialization = '';
  String? _signaturePath;

  // Clinic Profile Controllers
  final _clinicNameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _clinicPhoneCtrl = TextEditingController();
  final _clinicEmailCtrl = TextEditingController();
  String? _logoPath;

  // Print Config State
  final _footerTextCtrl = TextEditingController();
  final _followUpNoteCtrl = TextEditingController();
  bool _showPatientId = true;
  bool _showDate = true;
  bool _showAge = true;
  bool _showSex = true;
  bool _showContact = false;
  bool _showGenericName = true;
  bool _showInstructions = true;
  bool _showSignature = true;
  int _printTemplate = 1;
  String _defaultPrintLanguage = 'en';
  String _geminiApiKey = '';
  bool _isOfflineMode = false;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final db = DatabaseHelper.instance;
    _doctor = await db.getActiveDoctor();
    _clinic = await db.getClinicProfile();
    final printConfig = await SettingsService.getPrintConfig();

    // Legacy mapping for config text fields
    final legacyProfile = await SettingsService.getClinicProfile();

    setState(() {
      if (_doctor != null) {
        _doctorNameCtrl.text = _doctor!.fullName;
        _qualificationCtrl.text = _doctor!.qualification;
        _regNumberCtrl.text = _doctor!.registrationNumber;
        _docPhoneCtrl.text = _doctor!.phone ?? '';
        _docEmailCtrl.text = _doctor!.email ?? '';
        _specializationCode = _doctor!.specializationCode;
        _customSpecialization = _doctor!.customSpecialization ?? '';
        _signaturePath = _doctor!.signaturePath;
      }

      if (_clinic != null) {
        _clinicNameCtrl.text = _clinic!.clinicName;
        _addressCtrl.text = _clinic!.clinicAddress;
        _clinicPhoneCtrl.text = _clinic!.clinicPhone;
        _clinicEmailCtrl.text = _clinic!.email ?? '';
        _logoPath = _clinic!.logoPath;
      }

      _footerTextCtrl.text = legacyProfile['footer_text']!;
      _followUpNoteCtrl.text = legacyProfile['follow_up_note']!;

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

    final printLang = await SettingsService.getDefaultPrintLanguage();
    final apiKey = await SettingsService.getGeminiApiKey();
    final offline = await SettingsService.isOfflineMode();
    if (mounted) {
      setState(() {
        _defaultPrintLanguage = printLang;
        _geminiApiKey = apiKey ?? '';
        _isOfflineMode = offline;
      });
    }
  }

  Future<void> _pickImage(bool isLogo) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);

    if (pickedFile != null) {
      final appDocDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory(
        p.join(appDocDir.path, 'clinic_settings_images'),
      );
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }

      final extension = p.extension(pickedFile.path);
      final filename =
          '${isLogo ? 'logo' : 'signature'}_${DateTime.now().millisecondsSinceEpoch}$extension';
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
    _formKey.currentState!.save();

    final db = DatabaseHelper.instance;
    final now = DateTime.now().toIso8601String();

    // Save Clinic
    if (_clinic != null) {
      final updatedClinic = Clinic(
        id: _clinic!.id,
        clinicName: _clinicNameCtrl.text.trim(),
        clinicAddress: _addressCtrl.text.trim(),
        clinicPhone: _clinicPhoneCtrl.text.trim(),
        email: _clinicEmailCtrl.text.trim(),
        logoPath: _logoPath,
        consultationFee: _clinic!.consultationFee,
        createdAt: _clinic!.createdAt,
        updatedAt: now,
        isSynced: 0,
        syncStatus: 'pending',
      );
      await db.updateClinicProfile(updatedClinic);
    }

    // Save Doctor
    if (_doctor != null) {
      final updatedDoctor = Doctor(
        id: _doctor!.id,
        clinicId: _doctor!.clinicId,
        fullName: _doctorNameCtrl.text.trim(),
        displayName: _doctorNameCtrl.text
            .trim(), // Use full name as display name by default
        qualification: _qualificationCtrl.text.trim(),
        specializationCode: _specializationCode,
        specializationLabel: SpecializationMaster.getLabelByCode(
          _specializationCode,
        ),
        customSpecialization: _specializationCode == 'other'
            ? _customSpecialization
            : null,
        registrationNumber: _regNumberCtrl.text.trim(),
        phone: _docPhoneCtrl.text.trim(),
        email: _docEmailCtrl.text.trim(),
        signaturePath: _signaturePath,
        preferredPrescriptionLanguage: _doctor!.preferredPrescriptionLanguage,
        role: _doctor!.role,
        createdAt: _doctor!.createdAt,
        updatedAt: now,
        isSynced: 0,
        syncStatus: 'pending',
      );
      await db.updateDoctorProfile(updatedDoctor);
    }

    // Save Print Config & legacy text fields
    await SettingsService.setClinicProfile(
      clinicName: _clinicNameCtrl.text
          .trim(), // Keep sync for legacy PDFs if any
      address: _addressCtrl.text.trim(),
      phone: _clinicPhoneCtrl.text.trim(),
      doctorName: _doctorNameCtrl.text.trim(),
      qualification: _qualificationCtrl.text.trim(),
      regNumber: _regNumberCtrl.text.trim(),
      footerText: _footerTextCtrl.text.trim(),
      followUpNote: _followUpNoteCtrl.text.trim(),
      signaturePath: _signaturePath ?? '',
      logoPath: _logoPath ?? '',
    );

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

    await SettingsService.setDefaultPrintLanguage(_defaultPrintLanguage);
    await SettingsService.setGeminiApiKey(_geminiApiKey);
    await SettingsService.setOfflineMode(_isOfflineMode);

    await AuditService.logAction(
      entityType: 'settings',
      entityId: '0',
      action: 'update',
      summary: 'Updated clinic & doctor settings profiles',
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profiles & Settings saved successfully!'),
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profiles & Settings'),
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
                    const SectionHeader(title: 'System Settings'),
                    const SizedBox(height: AppSpacing.sm),
                    // ── Appearance: Theme Mode ──
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'App Theme',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          SegmentedButton<ThemeMode>(
                            segments: const [
                              ButtonSegment(
                                value: ThemeMode.system,
                                icon: Icon(Icons.brightness_auto, size: 16),
                                label: Text('System'),
                              ),
                              ButtonSegment(
                                value: ThemeMode.light,
                                icon: Icon(Icons.light_mode, size: 16),
                                label: Text('Light'),
                              ),
                              ButtonSegment(
                                value: ThemeMode.dark,
                                icon: Icon(Icons.dark_mode, size: 16),
                                label: Text('Dark'),
                              ),
                            ],
                            selected: {
                              context.watch<ClinicProvider>().themeMode,
                            },
                            onSelectionChanged: (Set<ThemeMode> val) {
                              if (val.isNotEmpty) {
                                context.read<ClinicProvider>().changeThemeMode(
                                  val.first,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                      child: DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          labelText: 'App Language',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        initialValue: context
                            .watch<ClinicProvider>()
                            .locale
                            .languageCode,
                        items: const [
                          DropdownMenuItem(value: 'en', child: Text('English')),
                          DropdownMenuItem(
                            value: 'hi',
                            child: Text('Hindi (हिन्दी)'),
                          ),
                          DropdownMenuItem(
                            value: 'bn',
                            child: Text('Bengali (বাংলা)'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            context.read<ClinicProvider>().changeLocale(val);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SwitchListTile(
                      title: const Text('Offline Mode (Local Storage Only)'),
                      subtitle: const Text(
                        'Disable backend sync and use local SQLite database',
                      ),
                      value: _isOfflineMode,
                      onChanged: (v) => setState(() => _isOfflineMode = v),
                      activeThumbColor: AppColors.error,
                      contentPadding: EdgeInsets.zero,
                    ),
                    const Divider(),

                    // Public Profile & Discoverability
                    const SectionHeader(title: 'Public Listing'),
                    const SizedBox(height: AppSpacing.sm),
                    ListTile(
                      leading: const Icon(
                        Icons.public,
                        color: AppColors.primary,
                      ),
                      title: const Text('Public Profile & Discoverability'),
                      subtitle: const Text(
                        'Manage your search listing and availability',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                const DoctorDiscoverabilityScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.schedule,
                        color: AppColors.secondary,
                      ),
                      title: const Text('Slot Management'),
                      subtitle: const Text(
                        'Configure working days, timings, and slot rules',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const SlotManagementScreen(),
                          ),
                        );
                      },
                    ),
                    const Divider(height: AppSpacing.xl),

                    const SectionHeader(title: 'Doctor Profile'),
                    const SizedBox(height: AppSpacing.sm),
                    _buildTextField(_doctorNameCtrl, 'Doctor Name', true),
                    _buildTextField(
                      _qualificationCtrl,
                      'Qualifications (e.g., MBBS, MD)',
                      true,
                    ),

                    Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          labelText: 'Specialization',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        initialValue: _specializationCode.isEmpty
                            ? 'gen_med'
                            : _specializationCode,
                        items: SpecializationMaster.specializations.map((s) {
                          return DropdownMenuItem<String>(
                            value: s['code'],
                            child: Text(s['label']!),
                          );
                        }).toList(),
                        onChanged: (val) =>
                            setState(() => _specializationCode = val!),
                      ),
                    ),
                    if (_specializationCode == 'other')
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: TextFormField(
                          initialValue: _customSpecialization,
                          decoration: InputDecoration(
                            labelText: 'Custom Specialization',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onSaved: (v) => _customSpecialization = v ?? '',
                        ),
                      ),

                    _buildTextField(
                      _regNumberCtrl,
                      'Registration Number',
                      true,
                    ),
                    _buildTextField(
                      _docPhoneCtrl,
                      'Doctor Phone',
                      false,
                      keyboardType: TextInputType.phone,
                    ),
                    _buildTextField(
                      _docEmailCtrl,
                      'Doctor Email',
                      false,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    _buildImagePicker(
                      'Signature',
                      _signaturePath,
                      () => _pickImage(false),
                    ),

                    const SizedBox(height: AppSpacing.lg),
                    const SectionHeader(title: 'Clinic Profile'),
                    const SizedBox(height: AppSpacing.sm),
                    _buildTextField(_clinicNameCtrl, 'Clinic Name', true),
                    _buildTextField(
                      _addressCtrl,
                      'Clinic Address',
                      false,
                      maxLines: 2,
                    ),
                    _buildTextField(
                      _clinicPhoneCtrl,
                      'Clinic Phone',
                      false,
                      keyboardType: TextInputType.phone,
                    ),
                    _buildTextField(
                      _clinicEmailCtrl,
                      'Clinic Email',
                      false,
                      keyboardType: TextInputType.emailAddress,
                    ),
                    _buildImagePicker(
                      'Clinic Logo',
                      _logoPath,
                      () => _pickImage(true),
                    ),

                    const SizedBox(height: AppSpacing.lg),
                    const SectionHeader(title: 'Prescription Customization'),
                    const SizedBox(height: AppSpacing.sm),
                    _buildTextField(
                      _footerTextCtrl,
                      'Default Footer Text',
                      false,
                      maxLines: 2,
                    ),
                    _buildTextField(
                      _followUpNoteCtrl,
                      'Default Follow-up Note',
                      false,
                      maxLines: 2,
                    ),

                    const SizedBox(height: 16),
                    const Text(
                      'Print Layout Template',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    DropdownButton<int>(
                      isExpanded: true,
                      value: _printTemplate,
                      items: const [
                        DropdownMenuItem(
                          value: 0,
                          child: Text("Minimal (Basic Fields)"),
                        ),
                        DropdownMenuItem(
                          value: 1,
                          child: Text("Detailed (Includes Patient Info)"),
                        ),
                        DropdownMenuItem(
                          value: 2,
                          child: Text("Letterhead (Space for pre-printed)"),
                        ),
                      ],
                      onChanged: (val) => setState(() => _printTemplate = val!),
                    ),

                    const SizedBox(height: 16),
                    const Text(
                      'Default Print Language',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    DropdownButton<String>(
                      isExpanded: true,
                      value: _defaultPrintLanguage,
                      items: const [
                        DropdownMenuItem(value: 'en', child: Text("English")),
                        DropdownMenuItem(
                          value: 'hi',
                          child: Text("Hindi (हिन्दी)"),
                        ),
                        DropdownMenuItem(
                          value: 'bn',
                          child: Text("Bengali (বাংলা)"),
                        ),
                      ],
                      onChanged: (val) =>
                          setState(() => _defaultPrintLanguage = val!),
                    ),

                    const SizedBox(height: 16),
                    const Text(
                      'Include on Prescription:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    _buildSwitch(
                      'Patient ID',
                      _showPatientId,
                      (v) => setState(() => _showPatientId = v),
                    ),
                    _buildSwitch(
                      'Date',
                      _showDate,
                      (v) => setState(() => _showDate = v),
                    ),
                    _buildSwitch(
                      'Age',
                      _showAge,
                      (v) => setState(() => _showAge = v),
                    ),
                    _buildSwitch(
                      'Sex',
                      _showSex,
                      (v) => setState(() => _showSex = v),
                    ),
                    _buildSwitch(
                      'Patient Contact',
                      _showContact,
                      (v) => setState(() => _showContact = v),
                    ),
                    _buildSwitch(
                      'Generic Name',
                      _showGenericName,
                      (v) => setState(() => _showGenericName = v),
                    ),
                    _buildSwitch(
                      'Medicine Instructions',
                      _showInstructions,
                      (v) => setState(() => _showInstructions = v),
                    ),
                    _buildSwitch(
                      'Doctor Signature',
                      _showSignature,
                      (v) => setState(() => _showSignature = v),
                    ),

                    const SizedBox(height: AppSpacing.lg),
                    if (kDebugMode) ...[
                      const SectionHeader(title: 'Developer Tools'),
                      const SizedBox(height: AppSpacing.sm),
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12.0),
                        child: Text(
                          'Phase 29: Local Integration Simulator - Test the contract layer by injecting sample payloads without building the patient app.',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      ),
                      PrimaryButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const LocalIntegrationSimulatorScreen(),
                            ),
                          );
                        },
                        icon: Icons.developer_mode,
                        text: 'Open Integration Simulator',
                        backgroundColor: AppColors.warning,
                        isFullWidth: true,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      PrimaryButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const ComponentGalleryScreen(),
                            ),
                          );
                        },
                        icon: Icons.palette_outlined,
                        text: 'Open Design System Gallery',
                        backgroundColor: AppColors.secondary,
                        isFullWidth: true,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    const SectionHeader(title: 'AI & Cloud Services'),
                    const SizedBox(height: AppSpacing.sm),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8.0),
                      child: Text(
                        'Optional: Add a Google Gemini API Key to enable automated prescription translations.',
                        style: TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ),
                    TextFormField(
                      initialValue: _geminiApiKey,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        hintText: 'AIzaSy...',
                      ),
                      obscureText: true,
                      onChanged: (val) => _geminiApiKey = val.trim(),
                    ),

                    const SizedBox(height: AppSpacing.xl),
                    PrimaryButton(
                      onPressed: _saveSettings,
                      text: 'Save Configure Settings',
                      isFullWidth: true,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    bool isRequired, {
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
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
        validator: isRequired
            ? (value) => (value == null || value.isEmpty)
                  ? 'This field is required'
                  : null
            : null,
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

  Widget _buildImagePicker(
    String label,
    String? currentPath,
    VoidCallback onPick,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          if (currentPath != null && currentPath.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: Image.file(File(currentPath), height: 40, width: 40),
            ),
          SecondaryButton(
            onPressed: onPick,
            icon: Icons.image,
            text: (currentPath == null || currentPath.isEmpty)
                ? 'Select Image'
                : 'Change',
            isFullWidth: false,
          ),
        ],
      ),
    );
  }
}
