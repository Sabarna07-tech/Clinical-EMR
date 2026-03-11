import 'package:flutter/material.dart';
import '../models/patient_communication.dart';
import '../models/reminder_template.dart';
import '../services/database_helper.dart';
import '../services/settings_service.dart';

class PatientCommunicationScreen extends StatefulWidget {
  final int patientId;
  final String patientName;
  final String patientLanguage;
  const PatientCommunicationScreen({Key? key, required this.patientId, required this.patientName, this.patientLanguage = 'en'}) : super(key: key);

  @override
  State<PatientCommunicationScreen> createState() => _PatientCommunicationScreenState();
}

class _PatientCommunicationScreenState extends State<PatientCommunicationScreen> {
  List<PatientCommunication> _communications = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    _communications = await DatabaseHelper.instance.getCommunicationsForPatient(widget.patientId);
    if (mounted) setState(() => _isLoading = false);
  }

  void _openComposer() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ReminderComposerScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          patientLanguage: widget.patientLanguage,
        ),
      ),
    ).then((_) => _load());
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'queued': return Colors.orange;
      case 'sent_future': return Colors.green;
      case 'dismissed': return Colors.grey;
      default: return Colors.blue;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'appointment': return Icons.calendar_today;
      case 'follow_up': return Icons.replay;
      case 'medication': return Icons.medication;
      case 'lab_test': return Icons.science;
      case 'education': return Icons.school;
      default: return Icons.message;
    }
  }

  void _showDetail(PatientCommunication c) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(_typeIcon(c.type), color: Colors.teal),
              const SizedBox(width: 8),
              Expanded(child: Text(c.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
            ]),
            const Divider(height: 20),
            Wrap(spacing: 8, children: [
              Chip(label: Text(c.status.toUpperCase()), backgroundColor: _statusColor(c.status).withOpacity(0.15)),
              Chip(label: Text(c.channel.replaceAll('_', ' ').toUpperCase()), backgroundColor: Colors.purple.shade50),
              Chip(label: Text('Lang: ${c.language.toUpperCase()}'), backgroundColor: Colors.blue.shade50),
            ]),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(8)),
              child: Text(c.body, style: const TextStyle(fontSize: 14, height: 1.5)),
            ),
            const SizedBox(height: 12),
            Text('Created: ${c.createdAt}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            const SizedBox(height: 16),
            if (c.status == 'draft') Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () async {
                  final updated = c.copyWith(status: 'dismissed');
                  await DatabaseHelper.instance.updateCommunication(updated);
                  Navigator.pop(ctx);
                  _load();
                },
                child: const Text('Dismiss'),
              )),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: ElevatedButton(
                onPressed: () async {
                  final updated = c.copyWith(status: 'queued');
                  await DatabaseHelper.instance.updateCommunication(updated);
                  Navigator.pop(ctx);
                  _load();
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Queued for future delivery.')));
                },
                child: const Text('Queue for Delivery'),
              )),
            ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Communications: ${widget.patientName}'),
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _communications.isEmpty
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.message_outlined, size: 64, color: Colors.grey.shade300),
              const SizedBox(height: 16),
              const Text('No communications yet.', style: TextStyle(fontSize: 16, color: Colors.grey)),
              const SizedBox(height: 8),
              const Text('Tap + to compose a reminder.', style: TextStyle(color: Colors.grey)),
            ]))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _communications.length,
              itemBuilder: (ctx, i) {
                final c = _communications[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(backgroundColor: _statusColor(c.status).withOpacity(0.15), child: Icon(_typeIcon(c.type), color: _statusColor(c.status))),
                    title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${c.type} • ${c.channel.replaceAll("_", " ")} • ${c.createdAt.split("T").first}', style: const TextStyle(fontSize: 12)),
                    trailing: Chip(label: Text(c.status.toUpperCase(), style: TextStyle(fontSize: 10, color: _statusColor(c.status))), backgroundColor: _statusColor(c.status).withOpacity(0.1), visualDensity: VisualDensity.compact),
                    onTap: () => _showDetail(c),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openComposer,
        child: const Icon(Icons.add),
        tooltip: 'New Communication',
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Reminder Composer Screen
// ─────────────────────────────────────────────
class _ReminderComposerScreen extends StatefulWidget {
  final int patientId;
  final String patientName;
  final String patientLanguage;
  const _ReminderComposerScreen({Key? key, required this.patientId, required this.patientName, required this.patientLanguage}) : super(key: key);

  @override
  State<_ReminderComposerScreen> createState() => _ReminderComposerScreenState();
}

class _ReminderComposerScreenState extends State<_ReminderComposerScreen> {
  String _selectedType = 'follow_up';
  String _selectedLanguage = 'en';
  String _selectedChannel = 'local_print';
  ReminderTemplate? _selectedTemplate;
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  bool _showPreview = false;
  String _clinicName = '';
  String _doctorName = '';

  static const _types = ['appointment', 'follow_up', 'medication', 'lab_test', 'education', 'general'];
  static const _languages = {'en': 'English', 'hi': 'Hindi', 'bn': 'Bengali', 'ta': 'Tamil', 'te': 'Telugu', 'mr': 'Marathi', 'gu': 'Gujarati', 'kn': 'Kannada'};
  static const _channels = {'local_print': 'Local / Print', 'sms_future': 'SMS (Future)', 'whatsapp_future': 'WhatsApp (Future)', 'app_future': 'App (Future)', 'email_future': 'Email (Future)'};

  @override
  void initState() {
    super.initState();
    _selectedLanguage = widget.patientLanguage;
    _loadClinicInfo();
  }

  Future<void> _loadClinicInfo() async {
    final profile = await SettingsService.getClinicProfile();
    _clinicName = profile['clinic_name'] ?? 'Clinic';
    _doctorName = profile['doctor_name'] ?? 'Doctor';
  }

  void _applyTemplate(ReminderTemplate template) {
    final vars = {
      'patient_name': widget.patientName,
      'doctor_name': _doctorName,
      'clinic_name': _clinicName,
      'date': '[date]',
      'time': '[time]',
      'test_names': '[test names]',
    };
    _titleCtrl.text = template.renderTitle(vars);
    _bodyCtrl.text = template.renderBody(vars);
    setState(() => _selectedTemplate = template);
  }

  Future<void> _save() async {
    if (_titleCtrl.text.isEmpty || _bodyCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Title and body are required.')));
      return;
    }

    final comm = PatientCommunication(
      patientId: widget.patientId,
      type: _selectedType,
      title: _titleCtrl.text,
      body: _bodyCtrl.text,
      language: _selectedLanguage,
      status: 'draft',
      channel: _selectedChannel,
      createdAt: DateTime.now().toIso8601String(),
    );

    await DatabaseHelper.instance.insertCommunication(comm);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Communication saved as draft.')));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchingTemplates = ReminderTemplateLibrary.getByType(_selectedType);

    return Scaffold(
      appBar: AppBar(title: const Text('Compose Reminder')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Type
          DropdownButtonFormField<String>(
            value: _selectedType,
            decoration: const InputDecoration(labelText: 'Communication Type', border: OutlineInputBorder()),
            items: _types.map((t) => DropdownMenuItem(value: t, child: Text(t.replaceAll('_', ' ').toUpperCase()))).toList(),
            onChanged: (v) => setState(() { _selectedType = v ?? 'follow_up'; _selectedTemplate = null; }),
          ),
          const SizedBox(height: 16),

          // Template
          if (matchingTemplates.isNotEmpty) ...[
            const Text('Quick Templates', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: matchingTemplates.map((t) => ActionChip(
              label: Text(t.titleEn, style: const TextStyle(fontSize: 12)),
              backgroundColor: _selectedTemplate?.id == t.id ? Colors.teal.shade100 : null,
              onPressed: () => _applyTemplate(t),
            )).toList()),
            const SizedBox(height: 16),
          ],

          // Language & Channel
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              value: _selectedLanguage,
              decoration: const InputDecoration(labelText: 'Language', border: OutlineInputBorder()),
              items: _languages.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => _selectedLanguage = v ?? 'en'),
            )),
            const SizedBox(width: 12),
            Expanded(child: DropdownButtonFormField<String>(
              value: _selectedChannel,
              decoration: const InputDecoration(labelText: 'Channel', border: OutlineInputBorder()),
              items: _channels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => _selectedChannel = v ?? 'local_print'),
            )),
          ]),
          const SizedBox(height: 16),

          // Title
          TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
          const SizedBox(height: 12),

          // Body
          TextField(controller: _bodyCtrl, decoration: const InputDecoration(labelText: 'Body', border: OutlineInputBorder(), alignLabelWithHint: true), maxLines: 8),
          const SizedBox(height: 16),

          // Preview Toggle
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: () => setState(() => _showPreview = !_showPreview),
            icon: Icon(_showPreview ? Icons.visibility_off : Icons.visibility),
            label: Text(_showPreview ? 'Hide Preview' : 'Show Preview'),
          )),

          if (_showPreview) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.teal.shade200),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.preview, color: Colors.teal, size: 18),
                  const SizedBox(width: 8),
                  Text('Preview (${_languages[_selectedLanguage]})', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
                ]),
                const Divider(),
                Text(_titleCtrl.text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                Text(_bodyCtrl.text, style: const TextStyle(height: 1.5)),
                const SizedBox(height: 8),
                Text('Channel: ${_channels[_selectedChannel]}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ]),
            ),
          ],

          const SizedBox(height: 24),
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save as Draft'),
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
          )),
        ]),
      ),
    );
  }
}
