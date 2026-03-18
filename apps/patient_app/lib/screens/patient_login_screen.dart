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
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<PatientAuthProvider>();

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
                            'Welcome Back',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            authProvider.isOtpRequested
                                ? 'Enter the OTP sent to your phone to continue'
                                : 'Log in with your registered phone number',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          if (!authProvider.isOtpRequested)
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
                                  : () => authProvider.isOtpRequested
                                        ? _verifyOtp(context)
                                        : _requestOtp(context),
                              child: authProvider.isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      authProvider.isOtpRequested
                                          ? 'Verify & Login'
                                          : 'Continue',
                                    ),
                            ),
                          ),
                          if (authProvider.isOtpRequested) ...[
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

    await context.read<PatientAuthProvider>().requestOtp(_phoneController.text);
  }

  Future<void> _verifyOtp(BuildContext context) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    await context.read<PatientAuthProvider>().verifyOtp(_otpController.text);
  }
}
