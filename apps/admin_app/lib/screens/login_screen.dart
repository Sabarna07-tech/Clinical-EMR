import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import '../core/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: AppCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('PulseDesk Admin Login', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.xl),
                TextField(
                  controller: _phoneController,
                  decoration: const InputDecoration(labelText: 'Phone Number'),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _otpController,
                  decoration: const InputDecoration(labelText: 'OTP'),
                  obscureText: true,
                ),
                const SizedBox(height: AppSpacing.xl),
                _loading
                    ? const CircularProgressIndicator()
                    : PrimaryButton(
                        isFullWidth: false,
                        text: 'Login',
                        onPressed: () async {
                          setState(() => _loading = true);
                          final auth = context.read<AuthProvider>();
                          final success = await auth.login(_phoneController.text, _otpController.text);
                          if (!mounted) return;
                          if (!success) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Login failed')),
                            );
                          }
                          setState(() => _loading = false);
                        },
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
