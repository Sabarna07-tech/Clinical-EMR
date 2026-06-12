import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:clinic_domain/models/specialization_master.dart';
import '../providers/auth_provider.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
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
  String _doctorPhone = '';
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
      final specialization = _specializationCode == 'other'
          ? _customSpecialization
          : SpecializationMaster.getLabelByCode(_specializationCode);

      final authProvider = context.read<AuthProvider>();
      final success = await authProvider.registerDoctor({
        'phone': _doctorPhone,
        'name': _doctorName,
        'specialization': specialization,
        'qualifications': _qualification,
        'registration_number': _registrationNumber,
        'clinic_name': _clinicName,
        'clinic_address': _clinicAddress,
        'clinic_phone': _clinicPhone,
      });

      if (!success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                authProvider.error ?? 'Failed to register clinic profile.',
              ),
            ),
          );
        }
        return;
      }

      if (!mounted) return;

      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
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
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Welcome! Let\'s set up your profile.',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Doctor Details Section
                    const SectionHeader(title: 'Doctor Details'),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Full Name (e.g. Dr. Jane Doe)',
                        prefixIcon: Icon(Icons.person),
                      ),
                      validator: (v) =>
                          v!.isEmpty ? 'Please enter your name' : null,
                      onSaved: (v) => _doctorName = v!,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Doctor Phone',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                      keyboardType: TextInputType.phone,
                      validator: (v) {
                        final value = v?.trim() ?? '';
                        if (value.isEmpty) return 'Please enter phone number';
                        if (value.length < 10) {
                          return 'Enter a valid phone number';
                        }
                        return null;
                      },
                      onSaved: (v) => _doctorPhone = (v ?? '').trim(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Qualifications (e.g. MBBS, MD)',
                        prefixIcon: Icon(Icons.school),
                      ),
                      validator: (v) => v!.isEmpty
                          ? 'Please enter your qualifications'
                          : null,
                      onSaved: (v) => _qualification = v!,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(
                        labelText: 'Specialization',
                        prefixIcon: Icon(Icons.medical_services),
                      ),
                      initialValue: _specializationCode,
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
                      const SizedBox(height: AppSpacing.md),
                      TextFormField(
                        decoration: const InputDecoration(
                          labelText: 'Custom Specialization',
                          prefixIcon: Icon(Icons.edit),
                        ),
                        validator: (v) => v!.isEmpty
                            ? 'Please specify your specialization'
                            : null,
                        onSaved: (v) => _customSpecialization = v!,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Registration Number',
                        prefixIcon: Icon(Icons.badge),
                      ),
                      validator: (v) => v!.isEmpty
                          ? 'Please enter your registration number'
                          : null,
                      onSaved: (v) => _registrationNumber = v!,
                    ),

                    const SizedBox(height: AppSpacing.xl),

                    // Clinic Details Section
                    const SectionHeader(title: 'Clinic Details'),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Clinic Name',
                        prefixIcon: Icon(Icons.local_hospital),
                      ),
                      validator: (v) =>
                          v!.isEmpty ? 'Please enter clinic name' : null,
                      onSaved: (v) => _clinicName = v!,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Clinic Address',
                        prefixIcon: Icon(Icons.location_on),
                      ),
                      maxLines: 2,
                      validator: (v) => v!.trim().isEmpty
                          ? 'Please enter clinic address'
                          : null,
                      onSaved: (v) => _clinicAddress = v ?? '',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Clinic Phone',
                        prefixIcon: Icon(Icons.phone),
                      ),
                      keyboardType: TextInputType.phone,
                      onSaved: (v) => _clinicPhone = v ?? '',
                    ),

                    const SizedBox(height: AppSpacing.xl),
                    PrimaryButton(
                      onPressed: _saveAndContinue,
                      text: 'Save and Continue',
                      isFullWidth: true,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
            ),
    );
  }
}
