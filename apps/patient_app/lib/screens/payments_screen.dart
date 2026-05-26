import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:flutter/material.dart';

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payments & Invoices')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.receipt_long, size: 64, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.md),
            const Text('No invoices available', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.sm),
            const Text('Your past invoices and payment history will appear here.'),
          ],
        ),
      ),
    );
  }
}
