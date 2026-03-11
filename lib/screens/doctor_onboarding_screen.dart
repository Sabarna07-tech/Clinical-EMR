import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/doctor.dart';
import '../models/clinic.dart';
import '../models/specialization_master.dart';
import '../services/database_helper.dart';
import '../services/audit_service.dart';
import 'home_screen.dart';

class DoctorOnboardingScreen extends StatefulWidget {
  const DoctorOnboardingScreen({super.key});

  @override
  State<DoctorOnboardingScreen> createState() => _DoctorOnboardingScreenState();
}

class _DoctorOnboardingScreenState extends State<DoctorOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  
  // Doctor Fields
  String _doctorName = '';
  String _qualification = '';
  String _specializationCode = 'gen_med';
  String _customSpecialization = '';
  String _registrationNumber = '';
  
  // Clinic Fields
  String _clinicName = '';
  String _clinicAddress = '';
  String _clinicPhone = '';

  bool _isSaving = false;

  Future<void> _saveAndContinue() async {
    if (!_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();

    setState(() => _isSaving = true);

    try {
      final db = DatabaseHelper.instance;
      final now = DateTime.now().toIso8601String();
      final uuid = const Uuid();

      final clinicId = uuid.v4();
      final doctorId = uuid.v4();

      final clinic = Clinic(
        id: clinicId,
        clinicName: _clinicName,
        clinicAddress: _clinicAddress,
        clinicPhone: _clinicPhone,
        createdAt: now,
        updatedAt: now,
      );

      final doctor = Doctor(
        id: doctorId,
        clinicId: clinicId,
        fullName: _doctorName,
        displayName: _doctorName,
        qualification: _qualification,
        specializationCode: _specializationCode,
        specializationLabel: SpecializationMaster.getLabelByCode(_specializationCode),
        customSpecialization: _specializationCode == 'other' ? _customSpecialization : null,
        registrationNumber: _registrationNumber,
        createdAt: now,
        updatedAt: now,
      );

      await db.saveClinicProfile(clinic);
      await db.saveDoctorProfile(doctor);

      await AuditService.logAction(
        entityType: 'system',
        entityId: 0,
        action: 'create',
        summary: 'Completed doctor and clinic onboarding setup.',
      );

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving setup: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinic Setup'),
        automaticallyImplyLeading: false,
      ),
      body: _isSaving
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Welcome! Let\'s set up your profile.',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    // Doctor Details Section
                    const _SectionHeader(title: 'Doctor Details'),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Full Name (e.g. Dr. Jane Doe)', prefixIcon: Icon(Icons.person)),
                      validator: (v) => v!.isEmpty ? 'Please enter your name' : null,
                      onSaved: (v) => _doctorName = v!,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Qualifications (e.g. MBBS, MD)', prefixIcon: Icon(Icons.school)),
                      validator: (v) => v!.isEmpty ? 'Please enter your qualifications' : null,
                      onSaved: (v) => _qualification = v!,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(labelText: 'Specialization', prefixIcon: Icon(Icons.medical_services)),
                      value: _specializationCode,
                      items: SpecializationMaster.specializations.map((s) {
                        return DropdownMenuItem<String>(
                          value: s['code'],
                          child: Text(s['label']!),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          _specializationCode = val!;
                        });
                      },
                    ),
                    if (_specializationCode == 'other') ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        decoration: const InputDecoration(labelText: 'Custom Specialization', prefixIcon: Icon(Icons.edit)),
                        validator: (v) => v!.isEmpty ? 'Please specify your specialization' : null,
                        onSaved: (v) => _customSpecialization = v!,
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Registration Number', prefixIcon: Icon(Icons.badge)),
                      validator: (v) => v!.isEmpty ? 'Please enter your registration number' : null,
                      onSaved: (v) => _registrationNumber = v!,
                    ),

                    const SizedBox(height: 32),

                    // Clinic Details Section
                    const _SectionHeader(title: 'Clinic Details'),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Clinic Name', prefixIcon: Icon(Icons.local_hospital)),
                      validator: (v) => v!.isEmpty ? 'Please enter clinic name' : null,
                      onSaved: (v) => _clinicName = v!,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Clinic Address', prefixIcon: Icon(Icons.location_on)),
                      maxLines: 2,
                      onSaved: (v) => _clinicAddress = v ?? '',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Clinic Phone', prefixIcon: Icon(Icons.phone)),
                      keyboardType: TextInputType.phone,
                      onSaved: (v) => _clinicPhone = v ?? '',
                    ),

                    const SizedBox(height: 32),
                    ElevatedButton(
                      onPressed: _saveAndContinue,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        textStyle: const TextStyle(fontSize: 18),
                      ),
                      child: const Text('Save and Continue'),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Text(
        title,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Theme.of(context).primaryColor),
      ),
    );
  }
}
