import 'package:flutter/material.dart';
import 'package:clinic_domain/models/patient_communication.dart';
import 'package:clinic_domain/models/reminder_template.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/settings_service.dart';
import '../services/ai_assist_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class PatientCommunicationScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String patientLanguage;
  const PatientCommunicationScreen({super.key, required this.patientId, required this.patientName, this.patientLanguage = 'en'});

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
      case 'queued': return AppColors.warning;
      case 'sent_future': return AppColors.success;
      case 'dismissed': return AppColors.textTertiary;
      default: return AppColors.primary;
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
              Chip(label: Text(c.status.toUpperCase()), backgroundColor: _statusColor(c.status).withValues(alpha: 0.15)),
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
                   if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                },
                child: const Text('Dismiss'),
              )),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: ElevatedButton(
                onPressed: () async {
                  final updated = c.copyWith(status: 'queued');
                  await DatabaseHelper.instance.updateCommunication(updated);
                   if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                   if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Queued for future delivery.')));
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
              Icon(Icons.message_outlined, size: 64, color: AppColors.textTertiary),
              const SizedBox(height: AppSpacing.md),
              const Text('No communications yet.', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
              const SizedBox(height: AppSpacing.sm),
              const Text('Tap + to compose a reminder.', style: TextStyle(color: AppColors.textSecondary)),
            ]))
          : ListView.builder(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: _communications.length,
              itemBuilder: (ctx, i) {
                final c = _communications[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(backgroundColor: _statusColor(c.status).withValues(alpha: 0.15), child: Icon(_typeIcon(c.type), color: _statusColor(c.status))),
                    title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${c.type} • ${c.channel.replaceAll("_", " ")} • ${c.createdAt.split("T").first}', style: const TextStyle(fontSize: 12)),
                    trailing: Chip(label: Text(c.status.toUpperCase(), style: TextStyle(fontSize: 10, color: _statusColor(c.status))), backgroundColor: _statusColor(c.status).withValues(alpha: 0.1), visualDensity: VisualDensity.compact),
                    onTap: () => _showDetail(c),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openComposer,
        tooltip: 'New Communication',
        child: const Icon(Icons.add),
      ),
    );
  }
}

// ─────────────────────────────────────────────
// Reminder Composer Screen
// ─────────────────────────────────────────────
class _ReminderComposerScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String patientLanguage;
  const _ReminderComposerScreen({required this.patientId, required this.patientName, required this.patientLanguage});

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
  bool _isAiDrafting = false;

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

  Future<void> _generateAiDraft() async {
    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Configure Gemini API Key.')));
      return;
    }

    setState(() => _isAiDrafting = true);

    try {
      final contextText = "Patient: ${widget.patientName}\nDoctor: $_doctorName\nClinic: $_clinicName\nType: ${_selectedType.replaceAll('_', ' ')}";
      final draft = await aiService.getCommunicationDraft(contextText, _languages[_selectedLanguage] ?? 'English', _selectedType);
      
      if (draft != null && mounted) {
        setState(() {
          _titleCtrl.text = draft.title;
          _bodyCtrl.text = draft.body;
        });
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to generate AI draft.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('AI Error: $e')));
    } finally {
      if (mounted) setState(() => _isAiDrafting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchingTemplates = ReminderTemplateLibrary.getByType(_selectedType);

    return Scaffold(
      appBar: AppBar(title: const Text('Compose Reminder')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Type
          DropdownButtonFormField<String>(
            initialValue: _selectedType,
            decoration: const InputDecoration(labelText: 'Communication Type', border: OutlineInputBorder()),
            items: _types.map((t) => DropdownMenuItem(value: t, child: Text(t.replaceAll('_', ' ').toUpperCase()))).toList(),
            onChanged: (v) => setState(() { _selectedType = v ?? 'follow_up'; _selectedTemplate = null; }),
          ),
          const SizedBox(height: 16),

          // Template
          if (matchingTemplates.isNotEmpty) ...[
            const SectionHeader(title: 'Quick Templates'),
            const SizedBox(height: AppSpacing.sm),
            Wrap(spacing: AppSpacing.sm, children: matchingTemplates.map((t) => ActionChip(
              label: Text(t.titleEn, style: const TextStyle(fontSize: 12)),
              backgroundColor: _selectedTemplate?.id == t.id ? AppColors.primary.withValues(alpha: 0.1) : null,
              onPressed: () => _applyTemplate(t),
            )).toList()),
            const SizedBox(height: AppSpacing.md),
          ],

          // Language & Channel
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              initialValue: _selectedLanguage,
              decoration: const InputDecoration(labelText: 'Language', border: OutlineInputBorder()),
              items: _languages.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => _selectedLanguage = v ?? 'en'),
            )),
            const SizedBox(width: 12),
            Expanded(child: DropdownButtonFormField<String>(
              initialValue: _selectedChannel,
              decoration: const InputDecoration(labelText: 'Channel', border: OutlineInputBorder()),
              items: _channels.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
              onChanged: (v) => setState(() => _selectedChannel = v ?? 'local_print'),
            )),
          ]),
          const SizedBox(height: 16),

          // AI Draft Button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Message Content', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              TextButton.icon(
                onPressed: _isAiDrafting ? null : _generateAiDraft,
                icon: _isAiDrafting ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome, size: 16),
                label: Text(_isAiDrafting ? 'Drafting...' : 'AI Draft'),
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 8),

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
                  const Icon(Icons.preview, color: AppColors.primary, size: 18),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Preview (${_languages[_selectedLanguage]})', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary)),
                ]),
                const Divider(),
                Text(_titleCtrl.text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: AppSpacing.sm),
                Text(_bodyCtrl.text, style: const TextStyle(height: 1.5)),
                const SizedBox(height: AppSpacing.sm),
                Text('Channel: ${_channels[_selectedChannel]}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ]),
            ),
          ],

          const SizedBox(height: AppSpacing.xl),
          PrimaryButton(
            onPressed: _save,
            icon: Icons.save,
            text: 'Save as Draft',
            isFullWidth: true,
          ),
        ]),
      ),
    );
  }
}

