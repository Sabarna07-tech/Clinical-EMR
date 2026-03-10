import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/demo_data_service.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({Key? key}) : super(key: key);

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
                'Demo data seeding',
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
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // App header
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.local_hospital, size: 64, color: Colors.teal),
                  const SizedBox(height: 12),
                  const Text('Clinic EMR', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    'Version $_version (Build $_buildNumber)',
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Lightweight Electronic Medical Records\nfor Single-Doctor Clinics',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Actions
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.history, color: Colors.teal),
                  title: const Text('View Changelog'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: _showChangelog,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.science,
                    color: _seeding ? Colors.grey : Colors.orange,
                  ),
                  title: const Text('Load Demo Data'),
                  subtitle: const Text('Adds sample records for testing'),
                  trailing: _seeding
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: _seeding ? null : _seedDemo,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Info
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Features', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  SizedBox(height: 8),
                  _FeatureItem(icon: Icons.people, text: 'Patient Management'),
                  _FeatureItem(icon: Icons.medical_services, text: 'Visit & Prescription'),
                  _FeatureItem(icon: Icons.picture_as_pdf, text: 'PDF Prescriptions'),
                  _FeatureItem(icon: Icons.calendar_month, text: 'Appointment Scheduling'),
                  _FeatureItem(icon: Icons.receipt_long, text: 'Billing & Receipts'),
                  _FeatureItem(icon: Icons.attach_file, text: 'Reports & Attachments'),
                  _FeatureItem(icon: Icons.analytics, text: 'Analytics Dashboard'),
                  _FeatureItem(icon: Icons.backup, text: 'Backup & Restore'),
                  _FeatureItem(icon: Icons.lock, text: 'PIN Lock Security'),
                ],
              ),
            ),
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
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.teal),
          const SizedBox(width: 10),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}
