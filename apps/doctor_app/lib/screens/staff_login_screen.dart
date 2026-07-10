import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../screens/pin_lock_screen.dart';
import '../services/security_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/app_card.dart';

class StaffLoginScreen extends StatefulWidget {
  const StaffLoginScreen({
    super.key,
    this.title = 'Staff Login',
    this.subtitle = 'Sign in with your staff phone number to continue',
  });

  final String title;
  final String subtitle;

  @override
  State<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends State<StaffLoginScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _handleContinue() async {
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    final provider = context.read<AuthProvider>();
    final ok = await provider.requestOtp(_phoneController.text);
    if (!mounted) return;

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OTP sent. Please enter it to continue.')),
      );
      return;
    }

    final errorText = provider.error?.trim();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          errorText != null && errorText.isNotEmpty
              ? errorText
              : 'Unable to send OTP',
        ),
      ),
    );
  }

  Future<void> _handleVerify() async {
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    final provider = context.read<AuthProvider>();
    final ok = await provider.verifyOtp(_otpController.text);
    if (!mounted) return;

    if (ok) {
      final isPinSet = await SecurityService.isPinSet();
      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => isPinSet
              ? const PinLockScreen()
              : const PinLockScreen(isSettingPin: true),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(provider.error ?? 'OTP verification failed')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final otpRequested = auth.isOtpRequested;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF8FAFC), Color(0xFFEFF6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: AppCard(
                borderRadius: AppRadius.xlBorder,
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(
                        Icons.local_hospital,
                        size: 44,
                        color: AppColors.primary,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        widget.subtitle,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      if (!otpRequested)
                        TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _handleContinue(),
                          decoration: const InputDecoration(
                            labelText: 'Phone Number',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                          validator: (value) {
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) return 'Phone number is required';
                            return null;
                          },
                        ),
                      if (otpRequested) ...[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'OTP sent to ${auth.pendingPhone ?? _phoneController.text.trim()}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          controller: _otpController,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _handleVerify(),
                          decoration: const InputDecoration(
                            labelText: 'Enter OTP',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                          validator: (value) {
                            if (!otpRequested) return null;
                            final text = value?.trim() ?? '';
                            if (text.isEmpty) return 'OTP is required';
                            return null;
                          },
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton(
                        onPressed: auth.isLoading
                            ? null
                            : (otpRequested ? _handleVerify : _handleContinue),
                        child: auth.isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                otpRequested ? 'Verify & Login' : 'Continue',
                              ),
                      ),
                      if (otpRequested) ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextButton(
                          onPressed: auth.isLoading
                              ? null
                              : () {
                                  _otpController.clear();
                                  auth.resetOtpFlow();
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
    );
  }
}
