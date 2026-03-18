import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_auth_provider.dart';
import '../providers/patient_dashboard_provider.dart';

class PatientProfileScreen extends StatelessWidget {
  const PatientProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();
    final patient = provider.patient;

    final displayName = patient?.name ?? 'Patient';
    final displayAge = patient?.age.toString() ?? '--';
    final displayBloodGroup = patient?.bloodGroup ?? '--';
    final displayPhone = patient?.phone ?? '--';
    final emergencyName = patient?.emergencyContact ?? 'Neha Mehta';
    final emergencyPhone = patient?.emergencyPhone ?? '+91 9876501234';
    final displayAddress =
        patient?.addressLine ?? patient?.address ?? 'Salt Lake, Kolkata';

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: AppRadius.lgBorder,
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  child: const Icon(
                    Icons.person,
                    color: AppColors.textInverse,
                    size: 30,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.textInverse,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Age $displayAge • Blood Group $displayBloodGroup',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textInverse.withValues(alpha: 0.92),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const DashboardCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.badge_outlined),
              title: Text('ABHA ID'),
              subtitle: Text('ABHA-11-4422-9988'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DashboardCard(
            child: Column(
              children: [
                _InfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: displayPhone,
                ),
                const Divider(),
                _InfoRow(
                  icon: Icons.contact_phone_outlined,
                  label: 'Emergency Contact',
                  value: '$emergencyName • $emergencyPhone',
                ),
                const Divider(),
                _InfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Address',
                  value: displayAddress,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DashboardCard(
            child: Column(
              children: [
                _ActionTile(
                  icon: Icons.edit_outlined,
                  title: 'Edit Profile',
                  onTap: () => _comingSoon(context),
                ),
                _ActionTile(
                  icon: Icons.language,
                  title: 'Language Preferences',
                  onTap: () => _comingSoon(context),
                ),
                _ActionTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Settings',
                  onTap: () => _comingSoon(context),
                ),
                _ActionTile(
                  icon: Icons.logout,
                  title: 'Log Out',
                  onTap: () => _logout(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _comingSoon(BuildContext context) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Feature coming soon')));
  }

  void _logout(BuildContext context) {
    context.read<PatientDashboardProvider>().clearSession();
    context.read<PatientAuthProvider>().logout();
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppColors.textSecondary),
      title: Text(label),
      subtitle: Text(value),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
