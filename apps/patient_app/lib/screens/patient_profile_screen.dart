import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_auth_provider.dart';
import '../providers/patient_dashboard_provider.dart';
import '../services/abdm_service.dart';
import 'notifications_screen.dart';
import 'family_accounts_screen.dart';
import 'payments_screen.dart';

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
          DashboardCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.badge_outlined),
              title: const Text('ABHA ID'),
              subtitle: Text(patient?.abhaId ?? 'Not Linked'),
              trailing: patient?.abhaId == null ? TextButton(
                onPressed: () => _showLinkAbhaDialog(context, provider),
                child: const Text('LINK NOW'),
              ) : const Icon(Icons.check_circle, color: AppColors.success),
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
                  onTap: () => _showEditProfileDialog(context, provider),
                ),
                _ActionTile(
                  icon: Icons.language,
                  title: 'Language Preferences',
                  onTap: () => _showLanguageDialog(context, provider),
                ),
                _ActionTile(
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy Settings',
                  onTap: () => _showPrivacyDialog(context, provider),
                ),
                _ActionTile(
                  icon: Icons.notifications_outlined,
                  title: 'Notifications',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
                    );
                  },
                ),
                _ActionTile(
                  icon: Icons.family_restroom_outlined,
                  title: 'Family & Proxy Accounts',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const FamilyAccountsScreen()),
                    );
                  },
                ),
                _ActionTile(
                  icon: Icons.receipt_long_outlined,
                  title: 'Payments & Invoices',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const PaymentsScreen()),
                    );
                  },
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

  void _logout(BuildContext context) {
    context.read<PatientDashboardProvider>().clearSession();
    context.read<PatientAuthProvider>().logout();
  }

  void _showLinkAbhaDialog(BuildContext context, PatientDashboardProvider provider) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link ABHA ID'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'ABHA Address or Number',
            hintText: 'e.g. 12-3456-7890-1234',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          ElevatedButton(
            onPressed: () async {
              if (controller.text.isNotEmpty) {
                final abdm = AbdmService();
                await abdm.linkAbhaId(controller.text);
                await provider.linkAbha(controller.text);
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('LINK'),
          ),
        ],
      ),
    );
  }

  void _showEditProfileDialog(BuildContext context, PatientDashboardProvider provider) {
    final patient = provider.patient;
    final nameCtrl = TextEditingController(text: patient?.name);
    final phoneCtrl = TextEditingController(text: patient?.phone);
    final addressCtrl = TextEditingController(text: patient?.addressLine ?? patient?.address);
    final bloodGroupCtrl = TextEditingController(text: patient?.bloodGroup);
    final dobCtrl = TextEditingController(text: patient?.dateOfBirth);
    final genderCtrl = TextEditingController(text: patient?.sex);
    final emergencyCtrl = TextEditingController(text: patient?.emergencyContact);
    final emergencyPhoneCtrl = TextEditingController(text: patient?.emergencyPhone);

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
              TextField(controller: dobCtrl, decoration: const InputDecoration(labelText: 'Date of Birth (YYYY-MM-DD)')),
              TextField(controller: genderCtrl, decoration: const InputDecoration(labelText: 'Gender')),
              TextField(controller: bloodGroupCtrl, decoration: const InputDecoration(labelText: 'Blood Group')),
              TextField(controller: addressCtrl, decoration: const InputDecoration(labelText: 'Address')),
              TextField(controller: emergencyCtrl, decoration: const InputDecoration(labelText: 'Emergency Contact Name')),
              TextField(controller: emergencyPhoneCtrl, decoration: const InputDecoration(labelText: 'Emergency Contact Phone')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCEL')),
          ElevatedButton(
            onPressed: () async {
              await provider.updateProfile({
                'name': nameCtrl.text,
                'phone': phoneCtrl.text,
                'address_line': addressCtrl.text,
                'dob': dobCtrl.text.isNotEmpty ? dobCtrl.text : null,
                'gender': genderCtrl.text,
                'blood_group': bloodGroupCtrl.text,
                'emergency_contact': emergencyCtrl.text,
                'emergency_phone': emergencyPhoneCtrl.text,
              });
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
  }

  void _showLanguageDialog(BuildContext context, PatientDashboardProvider provider) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Language Preferences'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('English'), leading: const Icon(Icons.radio_button_checked), onTap: () => Navigator.pop(ctx)),
            ListTile(title: const Text('Hindi'), leading: const Icon(Icons.radio_button_unchecked), onTap: () => Navigator.pop(ctx)),
            ListTile(title: const Text('Bengali'), leading: const Icon(Icons.radio_button_unchecked), onTap: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
  }

  void _showPrivacyDialog(BuildContext context, PatientDashboardProvider provider) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            final shareData = provider.getConsentStatus('data_share');
            final pushNotifications = provider.getConsentStatus('push_notifications');
            final twoFactor = provider.getConsentStatus('two_factor_auth');

            return AlertDialog(
              title: const Text('Privacy Settings'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: const Text('Share Data with Researchers'),
                    value: shareData,
                    onChanged: (v) async {
                      await provider.toggleConsent('data_share', v);
                      setState(() {});
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Allow Push Notifications'),
                    value: pushNotifications,
                    onChanged: (v) async {
                      await provider.toggleConsent('push_notifications', v);
                      setState(() {});
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Enable Two-Factor Auth'),
                    value: twoFactor,
                    onChanged: (v) async {
                      await provider.toggleConsent('two_factor_auth', v);
                      setState(() {});
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CLOSE')),
              ],
            );
          }
        );
      },
    );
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
