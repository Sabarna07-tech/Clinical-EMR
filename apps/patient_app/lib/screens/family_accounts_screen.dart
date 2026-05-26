import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:flutter/material.dart';

class FamilyAccountsScreen extends StatelessWidget {
  const FamilyAccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Family & Proxy Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Adding family members is not fully implemented in this demo.')),
          );
        },
        icon: const Icon(Icons.person_add),
        label: const Text('Add Member'),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.family_restroom, size: 64, color: AppColors.textTertiary),
            const SizedBox(height: AppSpacing.md),
            const Text('No family accounts linked', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.sm),
            const Text('Add family members to manage their appointments and records.'),
          ],
        ),
      ),
    );
  }
}
