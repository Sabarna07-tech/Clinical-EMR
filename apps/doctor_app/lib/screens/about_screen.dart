import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/demo_data_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String _version = '';
  String _buildNumber = '';
  bool _seeding = false;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _version = info.version;
        _buildNumber = info.buildNumber;
      });
    }
  }

  Future<void> _seedDemo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Load Demo Data?'),
        content: const Text(
          'This will add sample patients, visits, appointments, and invoices. '
          'Existing data will NOT be affected.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Load')),
        ],
      ),
    ) ?? false;

    if (!confirmed) return;
    setState(() => _seeding = true);
    await DemoDataService.seedDemoData();
    if (mounted) {
      setState(() => _seeding = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Demo data loaded successfully!')),
      );
    }
  }

  void _showChangelog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Changelog'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              _ChangelogEntry(version: '1.0.0', changes: [
                'Patient management with search',
                'Visit & prescription recording',
                'Prescription PDF generation',
                'Medicine master database',
                'Diagnosis templates',
                'Appointment scheduling & queue',
                'Billing & receipts with PDF',
                'Reports & attachments with scan mode',
                'Analytics dashboard with CSV/PDF export',
                'Audit logging & recycle bin',
                'Backup & restore',
                'PIN lock security',
                'Multi-tenant schema preparation',
                'AI-assisted clinical workflows',
                'Remote monitoring & communications',
              ]),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About PulseDesk')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // ── App Header ──
          DashboardCard(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl, horizontal: AppSpacing.xl),
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(color: AppColors.primary.withValues(alpha: 0.18), blurRadius: 20, offset: const Offset(0, 6)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset('assets/images/pulsedesk_logo.png', fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const Text('PulseDesk', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 0.3)),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'v$_version  •  Build $_buildNumber',
                  style: const TextStyle(fontSize: 13, color: AppColors.textTertiary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: AppRadius.pillBorder,
                  ),
                  child: const Text(
                    'Lightweight EMR for Single-Doctor Clinics',
                    style: TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // ── Quick Actions ──
          DashboardCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.history, color: AppColors.primary),
                  title: const Text('View Changelog'),
                  trailing: const Icon(Icons.chevron_right, size: 20, color: AppColors.textTertiary),
                  onTap: _showChangelog,
                ),
                if (kDebugMode) ...[
                  const Divider(height: 1, indent: AppSpacing.md, endIndent: AppSpacing.md),
                  ListTile(
                    leading: Icon(Icons.science, color: _seeding ? AppColors.textTertiary : AppColors.warning),
                    title: const Text('Load Demo Data'),
                    subtitle: const Text('Adds sample records for testing'),
                    trailing: _seeding
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.chevron_right, size: 20, color: AppColors.textTertiary),
                    onTap: _seeding ? null : _seedDemo,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── Contact & Support ──
          const SectionHeader(title: 'Support'),
          const SizedBox(height: AppSpacing.sm),
          DashboardCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.infoBg,
                        borderRadius: AppRadius.mdBorder,
                      ),
                      child: const Icon(Icons.support_agent, size: 20, color: AppColors.info),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Need Help?', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          SizedBox(height: 2),
                          Text('support@pulsedesk.app', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const Divider(height: 1),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'For bug reports, feature requests, or general inquiries, please reach out to the PulseDesk support team.',
                  style: TextStyle(fontSize: 12, color: AppColors.textTertiary, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── Features ──
          const SectionHeader(title: 'Key Features'),
          const SizedBox(height: AppSpacing.sm),
          DashboardCard(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
            child: Column(
              children: const [
                _FeatureItem(icon: Icons.people_outline, text: 'Patient Management & Profiles'),
                _FeatureItem(icon: Icons.medical_services_outlined, text: 'Visit & Prescription Recording'),
                _FeatureItem(icon: Icons.picture_as_pdf_outlined, text: 'Branded PDF Prescriptions & Receipts'),
                _FeatureItem(icon: Icons.calendar_month_outlined, text: 'Appointment Scheduling & Queue'),
                _FeatureItem(icon: Icons.receipt_long_outlined, text: 'Billing & Invoice Management'),
                _FeatureItem(icon: Icons.monitor_heart_outlined, text: 'Remote Patient Monitoring'),
                _FeatureItem(icon: Icons.auto_awesome_outlined, text: 'AI-Assisted Clinical Workflows'),
                _FeatureItem(icon: Icons.analytics_outlined, text: 'Analytics Dashboard & Export'),
                _FeatureItem(icon: Icons.backup_outlined, text: 'Backup & Restore'),
                _FeatureItem(icon: Icons.lock_outline, text: 'PIN Lock & Biometric Security'),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── Legal & Disclaimers ──
          const SectionHeader(title: 'Legal'),
          const SizedBox(height: AppSpacing.sm),
          _buildDisclaimerCard(
            title: 'Intended Use',
            icon: Icons.info_outline,
            color: AppColors.info,
            content: 'PulseDesk is a local-first Electronic Medical Record (EMR) workflow management tool assisting healthcare professionals. It does not replace professional clinical judgment.',
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildDisclaimerCard(
            title: 'AI Advisory Notice',
            icon: Icons.auto_awesome_outlined,
            color: AppColors.warning,
            content: 'Any AI-generated summaries, triage suggestions, or conversation drafts are advisory only. They MUST be reviewed by the consulting physician before saving or communicating to the patient.',
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildDisclaimerCard(
            title: 'Data Privacy',
            icon: Icons.shield_outlined,
            color: AppColors.success,
            content: 'Patient data is stored locally on this device. You are responsible for maintaining regular backups. Do not uninstall without exporting a backup first.',
          ),
          const SizedBox(height: AppSpacing.xl),

          // ── Footer ──
          Center(
            child: Column(
              children: [
                const Text(
                  'Made with care for doctors.',
                  style: TextStyle(fontSize: 12, color: AppColors.textTertiary, fontStyle: FontStyle.italic),
                ),
                const SizedBox(height: 4),
                Text(
                  '© ${DateTime.now().year} PulseDesk',
                  style: const TextStyle(fontSize: 11, color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  Widget _buildDisclaimerCard({required String title, required IconData icon, required Color color, required String content}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            content,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _ChangelogEntry extends StatelessWidget {
  final String version;
  final List<String> changes;
  const _ChangelogEntry({required this.version, required this.changes});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('v$version', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 4),
        ...changes.map((c) => Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 2),
          child: Text('• $c', style: const TextStyle(fontSize: 13)),
        )),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _FeatureItem extends StatelessWidget {
  final IconData icon;
  final String text;
  const _FeatureItem({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
