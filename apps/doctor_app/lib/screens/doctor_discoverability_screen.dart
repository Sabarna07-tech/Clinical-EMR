import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/clinic.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'package:clinic_ui_widgets/widgets/doctor_public_card.dart';

class DoctorDiscoverabilityScreen extends StatefulWidget {
  const DoctorDiscoverabilityScreen({super.key});

  @override
  State<DoctorDiscoverabilityScreen> createState() =>
      _DoctorDiscoverabilityScreenState();
}

class _DoctorDiscoverabilityScreenState
    extends State<DoctorDiscoverabilityScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _displayNameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _doctorCodeCtrl = TextEditingController();
  final _experienceCtrl = TextEditingController();
  final _durationCtrl = TextEditingController();
  final _mapAddressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();

  // Toggles and Selectors
  bool _isDiscoverable = false;
  bool _acceptingNewPatients = true;
  String _consultationMode = 'in_person'; // in_person, teleconsult, both

  // Tag caches
  List<String> _languages = [];
  final _languageCtrl = TextEditingController();

  Doctor? _currentDoctor;
  Clinic? _currentClinic;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCurrentData();
  }

  Future<void> _loadCurrentData() async {
    final doctor = await DatabaseHelper.instance.getActiveDoctor();
    final clinic = await DatabaseHelper.instance.getClinicProfile();

    setState(() {
      _currentDoctor = doctor;
      _currentClinic = clinic;
      _isLoading = false;

      if (doctor != null) {
        _displayNameCtrl.text = doctor.displayName;
        _bioCtrl.text = doctor.professionalBio;
        _doctorCodeCtrl.text = doctor.doctorCode;
        _experienceCtrl.text = doctor.yearsOfExperience?.toString() ?? '';
        _durationCtrl.text = doctor.defaultConsultationDurationMinutes
            .toString();
        _isDiscoverable = doctor.discoverableFlag == 1;
        _acceptingNewPatients = doctor.acceptingNewPatientsFlag == 1;
        _consultationMode = doctor.consultationModes;

        try {
          final decodedLangs = jsonDecode(doctor.languagesSupported);
          if (decodedLangs is List) {
            _languages = decodedLangs.map((e) => e.toString()).toList();
          }
        } catch (_) {}
      }

      if (clinic != null) {
        _mapAddressCtrl.text = clinic.mapDisplayAddress ?? '';
        _cityCtrl.text = clinic.city ?? '';
        _stateCtrl.text = clinic.state ?? '';
      }
    });
  }

  Future<void> _saveData() async {
    if (!_formKey.currentState!.validate()) return;

    // Quick validation for discovery flag
    if (_isDiscoverable) {
      if (_displayNameCtrl.text.isEmpty ||
          _bioCtrl.text.isEmpty ||
          _cityCtrl.text.isEmpty ||
          _languages.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'To be discoverable, you must set a Display Name, Bio, City, and at least one Language.',
            ),
          ),
        );
        setState(() => _isDiscoverable = false); // toggle it back off
        return;
      }
    }

    setState(() => _isLoading = true);

    try {
      if (_currentDoctor != null) {
        final newDoctor = Doctor(
          id: _currentDoctor!.id,
          clinicId: _currentDoctor!.clinicId,
          fullName: _currentDoctor!.fullName,
          qualification: _currentDoctor!.qualification,
          specializationCode: _currentDoctor!.specializationCode,
          specializationLabel: _currentDoctor!.specializationLabel,
          registrationNumber: _currentDoctor!.registrationNumber,
          createdAt: _currentDoctor!.createdAt,
          updatedAt: DateTime.now().toIso8601String(),
          displayName: _displayNameCtrl.text.trim(),
          professionalBio: _bioCtrl.text.trim(),
          doctorCode: _doctorCodeCtrl.text.trim(),
          yearsOfExperience: int.tryParse(_experienceCtrl.text.trim()),
          defaultConsultationDurationMinutes:
              int.tryParse(_durationCtrl.text.trim()) ?? 15,
          discoverableFlag: _isDiscoverable ? 1 : 0,
          acceptingNewPatientsFlag: _acceptingNewPatients ? 1 : 0,
          consultationModes: _consultationMode,
          languagesSupported: jsonEncode(_languages),
          customSpecialization: _currentDoctor!.customSpecialization,
          phone: _currentDoctor!.phone,
          email: _currentDoctor!.email,
          signaturePath: _currentDoctor!.signaturePath,
          preferredPrescriptionLanguage:
              _currentDoctor!.preferredPrescriptionLanguage,
        );

        await DatabaseHelper.instance.updateDoctorProfile(newDoctor);
        await AuditService.logUpdate(
          'Doctor',
          '0',
          'Updated discoverability settings: Discoverable=Old(\${_currentDoctor!.discoverableFlag}) -> New(\${newDoctor.discoverableFlag})',
        );
      }

      if (_currentClinic != null) {
        final newClinic = Clinic(
          id: _currentClinic!.id,
          clinicName: _currentClinic!.clinicName,
          clinicAddress: _currentClinic!.clinicAddress,
          clinicPhone: _currentClinic!.clinicPhone,
          createdAt: _currentClinic!.createdAt,
          updatedAt: DateTime.now().toIso8601String(),
          mapDisplayAddress: _mapAddressCtrl.text.trim().isEmpty
              ? null
              : _mapAddressCtrl.text.trim(),
          city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
          state: _stateCtrl.text.trim().isEmpty ? null : _stateCtrl.text.trim(),
          email: _currentClinic!.email,
          logoPath: _currentClinic!.logoPath,
          consultationFee: _currentClinic!.consultationFee,
        );

        await DatabaseHelper.instance.updateClinicProfile(newClinic);
      }

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Public Profile Saved')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: \$e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Generate a mock doctor for the real-time preview card
  Doctor _getPreviewDoctor(Doctor baseDoctor) {
    return Doctor(
      id: baseDoctor.id,
      clinicId: baseDoctor.clinicId,
      fullName: baseDoctor.fullName,
      qualification: baseDoctor.qualification,
      specializationCode: baseDoctor.specializationCode,
      specializationLabel: baseDoctor.specializationLabel,
      registrationNumber: baseDoctor.registrationNumber,
      createdAt: baseDoctor.createdAt,
      updatedAt: baseDoctor.updatedAt,
      displayName: _displayNameCtrl.text.isEmpty
          ? baseDoctor.fullName
          : _displayNameCtrl.text,
      professionalBio: _bioCtrl.text,
      yearsOfExperience: int.tryParse(_experienceCtrl.text),
      consultationModes: _consultationMode,
      languagesSupported: jsonEncode(_languages),
    );
  }

  Clinic _getPreviewClinic(Clinic baseClinic) {
    return Clinic(
      id: baseClinic.id,
      clinicName: baseClinic.clinicName,
      clinicAddress: baseClinic.clinicAddress,
      clinicPhone: baseClinic.clinicPhone,
      createdAt: baseClinic.createdAt,
      updatedAt: baseClinic.updatedAt,
      mapDisplayAddress: _mapAddressCtrl.text,
      city: _cityCtrl.text,
    );
  }

  void _addLanguage() {
    final lang = _languageCtrl.text.trim();
    if (lang.isNotEmpty && !_languages.contains(lang)) {
      setState(() {
        _languages.add(lang);
        _languageCtrl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _currentDoctor == null || _currentClinic == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Public Profile Settings'),
        actions: [
          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              ),
            )
          else
            TextButton(
              onPressed: _saveData,
              child: const Text('SAVE', style: TextStyle(color: Colors.white)),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Preview Header
            const SectionHeader(title: 'Live Preview'),
            const SizedBox(height: AppSpacing.sm),
            IgnorePointer(
              child: DoctorPublicCard(
                doctor: _getPreviewDoctor(_currentDoctor!),
                clinic: _getPreviewClinic(_currentClinic!),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Toggle Switches
            DashboardCard(
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                title: const Text(
                  'Make Profile Discoverable',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Allows patients to search and find you via public listings.',
                ),
                value: _isDiscoverable,
                onChanged: (val) {
                  setState(() => _isDiscoverable = val);
                },
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Doctor Settings
            const SectionHeader(title: 'Doctor Information'),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _displayNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Display Name (e.g. Dr. John D) *',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) => _isDiscoverable && (v == null || v.isEmpty)
                  ? 'Required for discoverability'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _doctorCodeCtrl,
              decoration: const InputDecoration(
                labelText: 'Search Code (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _experienceCtrl,
              decoration: const InputDecoration(
                labelText: 'Years of Experience',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _bioCtrl,
              decoration: const InputDecoration(
                labelText: 'Professional Bio *',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
              onChanged: (_) => setState(() {}),
            ),

            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Consultation Preferences'),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              title: const Text('Accepting New Patients'),
              contentPadding: EdgeInsets.zero,
              value: _acceptingNewPatients,
              onChanged: (val) => setState(() => _acceptingNewPatients = val),
            ),
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(
                labelText: 'Consultation Modes',
                border: OutlineInputBorder(),
              ),
              initialValue: _consultationMode,
              items: const [
                DropdownMenuItem(
                  value: 'in_person',
                  child: Text('In-Person Only'),
                ),
                DropdownMenuItem(
                  value: 'teleconsult',
                  child: Text('Teleconsult Only'),
                ),
                DropdownMenuItem(
                  value: 'both',
                  child: Text('Both In-Person & Teleconsult'),
                ),
              ],
              onChanged: (val) =>
                  setState(() => _consultationMode = val ?? 'in_person'),
            ),

            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Languages Spoken'),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _languageCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Add Language (e.g. English, Hindi)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PrimaryButton(
                  onPressed: _addLanguage,
                  text: 'Add',
                  isFullWidth: false,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _languages
                  .map(
                    (lang) => Chip(
                      label: Text(lang),
                      onDeleted: () => setState(() => _languages.remove(lang)),
                    ),
                  )
                  .toList(),
            ),

            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(title: 'Clinic Listing Information'),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _mapAddressCtrl,
              decoration: const InputDecoration(
                labelText: 'Map Display Address',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _cityCtrl,
                    decoration: const InputDecoration(
                      labelText: 'City *',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _stateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'State / Province',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 48),
          ],
        ),
      ),
    );
  }
}
