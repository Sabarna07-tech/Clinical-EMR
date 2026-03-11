import 'package:flutter/material.dart';
import '../models/patient_vital.dart';
import '../models/blood_glucose_log.dart';
import '../models/insulin_log.dart';
import '../models/health_reminder.dart';
import '../services/database_helper.dart';
import '../services/audit_service.dart';
import '../utils/health_monitoring_rules.dart';

class PatientMonitoringScreen extends StatefulWidget {
  final int patientId;
  final String patientName;
  const PatientMonitoringScreen({Key? key, required this.patientId, required this.patientName}) : super(key: key);

  @override
  State<PatientMonitoringScreen> createState() => _PatientMonitoringScreenState();
}

class _PatientMonitoringScreenState extends State<PatientMonitoringScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<PatientVital> _vitals = [];
  List<BloodGlucoseLog> _glucoseLogs = [];
  List<InsulinLog> _insulinLogs = [];
  List<HealthReminder> _reminders = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    _vitals = await DatabaseHelper.instance.getVitalsForPatient(widget.patientId);
    _glucoseLogs = await DatabaseHelper.instance.getGlucoseLogsForPatient(widget.patientId);
    _insulinLogs = await DatabaseHelper.instance.getInsulinLogsForPatient(widget.patientId);
    _reminders = await DatabaseHelper.instance.getRemindersForPatient(widget.patientId);
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  void dispose() { _tabController.dispose(); super.dispose(); }

  // ── Simulation ──
  Future<void> _simulatePatientVital() async {
    final now = DateTime.now().toIso8601String();
    // Simulate a high glucose reading from patient app
    await DatabaseHelper.instance.insertGlucoseLog(BloodGlucoseLog(
      patientId: widget.patientId,
      glucoseType: 'fasting',
      value: 145, // above threshold
      sourceType: 'patient_app',
      recordedAt: now,
      enteredBy: 'patient',
      reviewStatus: 'unreviewed',
      notes: 'Simulated patient-app submission',
    ));
    await DatabaseHelper.instance.insertVital(PatientVital(
      patientId: widget.patientId,
      vitalType: 'blood_pressure',
      value: 152,
      value2: 95,
      unit: 'mmHg',
      sourceType: 'patient_app',
      recordedAt: now,
      enteredBy: 'patient',
      reviewStatus: 'unreviewed',
      notes: 'Simulated patient-app submission',
    ));
    await AuditService.logCreate('monitoring_sim', 0, 'Simulated patient monitoring data for patient ${widget.patientId}');
    _loadAll();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mock patient vitals injected!')));
  }

  // ── Manual Entry Dialogs ──
  void _showAddVitalDialog() {
    String vitalType = 'blood_pressure';
    final valueCtrl = TextEditingController();
    final value2Ctrl = TextEditingController();
    final notesCtrl = TextEditingController();

    showDialog(context: context, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setDlgState) {
        return AlertDialog(
          title: const Text('Add Vital'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: vitalType,
              items: ['blood_pressure', 'pulse', 'temperature', 'spo2', 'weight', 'height']
                .map((t) => DropdownMenuItem(value: t, child: Text(t.replaceAll('_', ' ').toUpperCase()))).toList(),
              onChanged: (v) => setDlgState(() => vitalType = v ?? 'blood_pressure'),
              decoration: const InputDecoration(labelText: 'Vital Type'),
            ),
            TextField(controller: valueCtrl, decoration: const InputDecoration(labelText: 'Value'), keyboardType: TextInputType.number),
            if (vitalType == 'blood_pressure')
              TextField(controller: value2Ctrl, decoration: const InputDecoration(labelText: 'Diastolic'), keyboardType: TextInputType.number),
            TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes (optional)')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final val = double.tryParse(valueCtrl.text);
                if (val == null) return;
                final val2 = double.tryParse(value2Ctrl.text);
                final units = {'blood_pressure': 'mmHg', 'pulse': 'bpm', 'temperature': '°C', 'spo2': '%', 'weight': 'kg', 'height': 'cm'};
                await DatabaseHelper.instance.insertVital(PatientVital(
                  patientId: widget.patientId,
                  vitalType: vitalType,
                  value: val,
                  value2: val2,
                  unit: units[vitalType] ?? '',
                  recordedAt: DateTime.now().toIso8601String(),
                  reviewStatus: 'reviewed',
                  notes: notesCtrl.text.isEmpty ? null : notesCtrl.text,
                ));
                Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Save'),
            ),
          ],
        );
      });
    });
  }

  void _showAddGlucoseDialog() {
    String glucoseType = 'fasting';
    final valueCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    showDialog(context: context, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setDlgState) {
        return AlertDialog(
          title: const Text('Add Glucose Reading'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: glucoseType,
              items: ['fasting', 'postprandial', 'random']
                .map((t) => DropdownMenuItem(value: t, child: Text(t.toUpperCase()))).toList(),
              onChanged: (v) => setDlgState(() => glucoseType = v ?? 'fasting'),
              decoration: const InputDecoration(labelText: 'Type'),
            ),
            TextField(controller: valueCtrl, decoration: const InputDecoration(labelText: 'Value (mg/dL)'), keyboardType: TextInputType.number),
            TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes (optional)')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final val = double.tryParse(valueCtrl.text);
                if (val == null) return;
                await DatabaseHelper.instance.insertGlucoseLog(BloodGlucoseLog(
                  patientId: widget.patientId,
                  glucoseType: glucoseType,
                  value: val,
                  recordedAt: DateTime.now().toIso8601String(),
                  reviewStatus: 'reviewed',
                  notes: notesCtrl.text.isEmpty ? null : notesCtrl.text,
                ));
                Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Save'),
            ),
          ],
        );
      });
    });
  }

  void _showAddInsulinDialog() {
    String insulinType = 'basal';
    final doseCtrl = TextEditingController();
    final brandCtrl = TextEditingController();

    showDialog(context: context, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, setDlgState) {
        return AlertDialog(
          title: const Text('Add Insulin Dose'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: insulinType,
              items: ['basal', 'bolus', 'mixed', 'other']
                .map((t) => DropdownMenuItem(value: t, child: Text(t.toUpperCase()))).toList(),
              onChanged: (v) => setDlgState(() => insulinType = v ?? 'basal'),
              decoration: const InputDecoration(labelText: 'Type'),
            ),
            TextField(controller: doseCtrl, decoration: const InputDecoration(labelText: 'Dose (units)'), keyboardType: TextInputType.number),
            TextField(controller: brandCtrl, decoration: const InputDecoration(labelText: 'Brand (optional)')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final dose = double.tryParse(doseCtrl.text);
                if (dose == null) return;
                await DatabaseHelper.instance.insertInsulinLog(InsulinLog(
                  patientId: widget.patientId,
                  insulinType: insulinType,
                  dose: dose,
                  brandName: brandCtrl.text.isEmpty ? null : brandCtrl.text,
                  recordedAt: DateTime.now().toIso8601String(),
                  reviewStatus: 'reviewed',
                ));
                Navigator.pop(ctx);
                _loadAll();
              },
              child: const Text('Save'),
            ),
          ],
        );
      });
    });
  }

  // ── Review Helpers ──
  Color _statusColor(String status) {
    switch (status) {
      case 'reviewed': return Colors.green;
      case 'flagged': return Colors.red;
      case 'ignored': return Colors.grey;
      default: return Colors.orange;
    }
  }

  Widget _statusChip(String status) {
    return Chip(
      label: Text(status.toUpperCase(), style: TextStyle(fontSize: 10, color: _statusColor(status))),
      backgroundColor: _statusColor(status).withOpacity(0.1),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
    );
  }

  // ── Vitals Tab ──
  Widget _buildVitalsTab() {
    if (_vitals.isEmpty) return const Center(child: Text('No vitals recorded yet.'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _vitals.length,
      itemBuilder: (ctx, i) {
        final v = _vitals[i];
        final flag = HealthMonitoringRules.flagVital(v.vitalType, v.value, value2: v.value2);
        return Card(
          color: flag != null ? Colors.red.shade50 : null,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: ListTile(
            leading: Icon(
              v.vitalType == 'blood_pressure' ? Icons.favorite : v.vitalType == 'pulse' ? Icons.monitor_heart : v.vitalType == 'spo2' ? Icons.air : Icons.thermostat,
              color: flag != null ? Colors.red : Colors.teal,
            ),
            title: Text('${v.vitalType.replaceAll('_', ' ').toUpperCase()}: ${v.value.toStringAsFixed(0)}${v.value2 != null ? '/${v.value2!.toStringAsFixed(0)}' : ''} ${v.unit}'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.recordedAt.split('T').first, style: const TextStyle(fontSize: 12)),
              if (flag != null) Text('⚠ $flag', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
              if (v.sourceType == 'patient_app') const Text('📱 Patient submitted', style: TextStyle(fontSize: 11, color: Colors.purple)),
            ]),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              _statusChip(v.reviewStatus),
              if (v.reviewStatus == 'unreviewed') PopupMenuButton<String>(
                onSelected: (val) async {
                  await DatabaseHelper.instance.updateVitalReviewStatus(v.id!, val);
                  _loadAll();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'reviewed', child: Text('Mark Reviewed')),
                  const PopupMenuItem(value: 'flagged', child: Text('Flag')),
                  const PopupMenuItem(value: 'ignored', child: Text('Ignore')),
                ],
              ),
            ]),
          ),
        );
      },
    );
  }

  // ── Glucose Tab ──
  Widget _buildGlucoseTab() {
    if (_glucoseLogs.isEmpty) return const Center(child: Text('No glucose logs recorded yet.'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _glucoseLogs.length,
      itemBuilder: (ctx, i) {
        final g = _glucoseLogs[i];
        final flag = HealthMonitoringRules.flagGlucose(g.glucoseType, g.value);
        return Card(
          color: flag != null ? Colors.red.shade50 : null,
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: ListTile(
            leading: Icon(Icons.bloodtype, color: flag != null ? Colors.red : Colors.blue),
            title: Text('${g.glucoseType.toUpperCase()}: ${g.value.toStringAsFixed(0)} mg/dL'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.recordedAt.split('T').first, style: const TextStyle(fontSize: 12)),
              if (flag != null) Text('⚠ $flag', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
              if (g.sourceType == 'patient_app') const Text('📱 Patient submitted', style: TextStyle(fontSize: 11, color: Colors.purple)),
            ]),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              _statusChip(g.reviewStatus),
              if (g.reviewStatus == 'unreviewed') PopupMenuButton<String>(
                onSelected: (val) async {
                  await DatabaseHelper.instance.updateGlucoseReviewStatus(g.id!, val);
                  _loadAll();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'reviewed', child: Text('Mark Reviewed')),
                  const PopupMenuItem(value: 'flagged', child: Text('Flag')),
                  const PopupMenuItem(value: 'ignored', child: Text('Ignore')),
                ],
              ),
            ]),
          ),
        );
      },
    );
  }

  // ── Insulin Tab ──
  Widget _buildInsulinTab() {
    if (_insulinLogs.isEmpty) return const Center(child: Text('No insulin logs recorded yet.'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _insulinLogs.length,
      itemBuilder: (ctx, i) {
        final log = _insulinLogs[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: ListTile(
            leading: const Icon(Icons.medical_services, color: Colors.teal),
            title: Text('${log.insulinType.toUpperCase()}: ${log.dose.toStringAsFixed(1)} units'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(log.recordedAt.split('T').first, style: const TextStyle(fontSize: 12)),
              if (log.brandName != null) Text('Brand: ${log.brandName}', style: const TextStyle(fontSize: 12)),
            ]),
            trailing: _statusChip(log.reviewStatus),
          ),
        );
      },
    );
  }

  // ── Reminders Tab ──
  Widget _buildRemindersTab() {
    if (_reminders.isEmpty) return const Center(child: Text('No health reminders found.'));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _reminders.length,
      itemBuilder: (ctx, i) {
        final r = _reminders[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: ListTile(
            leading: Icon(
              r.reminderType == 'medication' ? Icons.medication : r.reminderType == 'glucose_check' ? Icons.bloodtype : Icons.notifications,
              color: Colors.indigo,
            ),
            title: Text(r.title),
            subtitle: Text('${r.reminderType.replaceAll('_', ' ')} | ${r.scheduledAt.split('T').first}'),
            trailing: Chip(
              label: Text(r.status.toUpperCase(), style: const TextStyle(fontSize: 10)),
              backgroundColor: r.status == 'completed' ? Colors.green.shade50 : Colors.orange.shade50,
              visualDensity: VisualDensity.compact,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Monitoring: ${widget.patientName}'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.add),
            onSelected: (val) {
              switch (val) {
                case 'vital': _showAddVitalDialog(); break;
                case 'glucose': _showAddGlucoseDialog(); break;
                case 'insulin': _showAddInsulinDialog(); break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'vital', child: Text('Add Vital')),
              const PopupMenuItem(value: 'glucose', child: Text('Add Glucose')),
              const PopupMenuItem(value: 'insulin', child: Text('Add Insulin')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.add_to_queue),
            tooltip: 'Simulate Patient Log',
            onPressed: _simulatePatientVital,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.monitor_heart), text: 'Vitals'),
            Tab(icon: Icon(Icons.bloodtype), text: 'Glucose'),
            Tab(icon: Icon(Icons.medical_services), text: 'Insulin'),
            Tab(icon: Icon(Icons.notifications_active), text: 'Reminders'),
          ],
        ),
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : TabBarView(
            controller: _tabController,
            children: [
              _buildVitalsTab(),
              _buildGlucoseTab(),
              _buildInsulinTab(),
              _buildRemindersTab(),
            ],
          ),
    );
  }
}
