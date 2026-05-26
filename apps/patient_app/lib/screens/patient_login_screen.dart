import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_auth_provider.dart';

class PatientLoginScreen extends StatefulWidget {
  const PatientLoginScreen({super.key});

  @override
  State<PatientLoginScreen> createState() => _PatientLoginScreenState();
}

class _PatientLoginScreenState extends State<PatientLoginScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();
  
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _clinicIdController = TextEditingController();
  final TextEditingController _dobController = TextEditingController();
  final TextEditingController _genderController = TextEditingController();
  
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _nameController.dispose();
    _clinicIdController.dispose();
    _dobController.dispose();
    _genderController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<PatientAuthProvider>();

    String stepText = 'Step 1 of 2 • Enter your registered phone number';
    if (authProvider.isRegistrationRequired) {
      stepText = 'Step 2 of 3 • Enter your details to register';
    } else if (authProvider.isOtpRequested) {
      stepText = 'Step 2 of 2 • Enter OTP to verify your account';
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.background, AppColors.surfaceMuted],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.xlBorder,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Icon(
                            Icons.health_and_safety_rounded,
                            color: AppColors.primary,
                            size: 44,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            authProvider.isRegistrationRequired ? 'Patient Registration' : 'Patient Login',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            stepText,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          
                          if (!authProvider.isOtpRequested && !authProvider.isRegistrationRequired)
                            TextFormField(
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _requestOtp(context),
                              decoration: const InputDecoration(
                                labelText: 'Phone Number',
                                hintText: '+91 9876543210',
                                prefixIcon: Icon(Icons.phone_outlined),
                              ),
                              validator: (value) {
                                final input = (value ?? '').trim();
                                if (input.isEmpty) {
                                  return 'Phone number is required';
                                }
                                if (input.length < 10) {
                                  return 'Enter a valid phone number';
                                }
                                return null;
                              },
                            ),

                          if (authProvider.isRegistrationRequired) ...[
                            TextFormField(
                              controller: _nameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              validator: (value) {
                                if (authProvider.isRegistrationRequired && (value ?? '').trim().isEmpty) {
                                  return 'Name is required';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextFormField(
                              controller: _clinicIdController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Clinic Invite Code',
                                hintText: 'Enter valid Clinic ID UUID',
                                prefixIcon: Icon(Icons.local_hospital_outlined),
                              ),
                              validator: (value) {
                                if (authProvider.isRegistrationRequired && (value ?? '').trim().isEmpty) {
                                  return 'Invite code (Clinic ID) is required';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextFormField(
                              controller: _dobController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Date of Birth (Optional)',
                                hintText: 'YYYY-MM-DD',
                                prefixIcon: Icon(Icons.calendar_today_outlined),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextFormField(
                              controller: _genderController,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _register(context),
                              decoration: const InputDecoration(
                                labelText: 'Gender (Optional)',
                                hintText: 'Male / Female / Other',
                                prefixIcon: Icon(Icons.people_outline),
                              ),
                            ),
                          ],

                          if (authProvider.isOtpRequested) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.08,
                                ),
                                borderRadius: AppRadius.mdBorder,
                              ),
                              child: Text(
                                'OTP sent to ${authProvider.pendingPhone ?? _phoneController.text.trim()}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextFormField(
                              controller: _otpController,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _verifyOtp(context),
                              decoration: const InputDecoration(
                                labelText: 'Enter OTP',
                                hintText: '123456',
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                              validator: (value) {
                                if (!authProvider.isOtpRequested) {
                                  return null;
                                }
                                final input = (value ?? '').trim();
                                if (input.isEmpty) {
                                  return 'OTP is required';
                                }
                                if (input.length < 4) {
                                  return 'Enter a valid OTP';
                                }
                                return null;
                              },
                            ),
                          ],
                          if (authProvider.errorMessage != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              authProvider.errorMessage!,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.error),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          SizedBox(
                            height: 50,
                            child: FilledButton(
                              onPressed: authProvider.isLoading
                                  ? null
                                  : () {
                                      if (authProvider.isRegistrationRequired) {
                                        _register(context);
                                      } else if (authProvider.isOtpRequested) {
                                        _verifyOtp(context);
                                      } else {
                                        _requestOtp(context);
                                      }
                                    },
                              child: authProvider.isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      authProvider.isRegistrationRequired
                                          ? 'Register'
                                          : authProvider.isOtpRequested
                                              ? 'Verify & Login'
                                              : 'Request OTP',
                                    ),
                            ),
                          ),
                          if (authProvider.isOtpRequested || authProvider.isRegistrationRequired) ...[
                            const SizedBox(height: AppSpacing.sm),
                            TextButton(
                              onPressed: authProvider.isLoading
                                  ? null
                                  : () {
                                      _otpController.clear();
                                      context
                                          .read<PatientAuthProvider>()
                                          .resetOtpFlow();
                                    },
                              child: const Text('Use different phone number'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _requestOtp(BuildContext context) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final ok = await context.read<PatientAuthProvider>().requestOtp(
      _phoneController.text,
    );
    if (!context.mounted) {
      return;
    }

    if (ok && context.read<PatientAuthProvider>().isOtpRequested) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OTP sent. Please enter it to continue.')),
      );
    }
  }

  Future<void> _register(BuildContext context) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final ok = await context.read<PatientAuthProvider>().registerPatient(
      name: _nameController.text,
      clinicId: _clinicIdController.text,
      dob: _dobController.text.isNotEmpty ? _dobController.text : null,
      gender: _genderController.text.isNotEmpty ? _genderController.text : null,
    );

    if (!context.mounted) {
      return;
    }

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registration successful. OTP sent.')),
      );
    }
  }

  Future<void> _verifyOtp(BuildContext context) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final ok = await context.read<PatientAuthProvider>().verifyOtp(
      _otpController.text,
    );
    if (!context.mounted || ok) {
      return;
    }

    final provider = context.read<PatientAuthProvider>();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(provider.errorMessage ?? 'OTP verification failed'),
      ),
    );
  }
}
