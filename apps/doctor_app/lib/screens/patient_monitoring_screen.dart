import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/blood_glucose_log.dart';
import 'package:clinic_domain/models/insulin_log.dart';
import 'package:clinic_domain/models/health_reminder.dart';
import 'package:clinic_domain/models/ai_assist_models.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';
import '../services/ai_assist_service.dart';
import '../services/settings_service.dart';
import '../services/api_reminder_repository.dart';
import 'package:clinic_ui_widgets/utils/health_monitoring_rules.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';

class PatientMonitoringScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final bool isEmbedded;
  const PatientMonitoringScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.isEmbedded = false,
  });

  @override
  State<PatientMonitoringScreen> createState() =>
      _PatientMonitoringScreenState();
}

class _PatientMonitoringScreenState extends State<PatientMonitoringScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<PatientVital> _vitals = [];
  List<BloodGlucoseLog> _glucoseLogs = [];
  List<InsulinLog> _insulinLogs = [];
  List<HealthReminder> _reminders = [];
  bool _isLoading = true;

  StructuredMonitoringSummary? _aiSummary;
  bool _isGeneratingSummary = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    _vitals = await DatabaseHelper.instance.getVitalsForPatient(
      widget.patientId,
    );
    _glucoseLogs = await DatabaseHelper.instance.getGlucoseLogsForPatient(
      widget.patientId,
    );
    _insulinLogs = await DatabaseHelper.instance.getInsulinLogsForPatient(
      widget.patientId,
    );
    final isOffline = await SettingsService.isOfflineMode();
    if (!isOffline) {
      try {
        final repo = ApiReminderRepository();
        final backendReminders = await repo.listReminders(
          patientId: widget.patientId,
        );
        _reminders = backendReminders
            .map((r) => HealthReminder.fromMap(r))
            .toList();
      } catch (e) {
        _reminders = await DatabaseHelper.instance.getRemindersForPatient(
          widget.patientId,
        );
      }
    } else {
      _reminders = await DatabaseHelper.instance.getRemindersForPatient(
        widget.patientId,
      );
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Simulation ──
  Future<void> _simulatePatientVital() async {
    final now = DateTime.now().toIso8601String();
    // Simulate a high glucose reading from patient app
    await DatabaseHelper.instance.insertGlucoseLog(
      BloodGlucoseLog(
        patientId: widget.patientId,
        glucoseType: 'fasting',
        value: 145, // above threshold
        sourceType: 'patient_app',
        recordedAt: now,
        enteredBy: 'patient',
        reviewStatus: 'unreviewed',
        notes: 'Simulated patient-app submission',
      ),
    );
    await DatabaseHelper.instance.insertVital(
      PatientVital(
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
      ),
    );
    await AuditService.logCreate(
      'monitoring_sim',
      '0',
      'Simulated patient monitoring data for patient ${widget.patientId}',
    );
    _loadAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mock patient vitals injected!')),
      );
    }
  }

  Future<void> _generateTrendSummary() async {
    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      // AI unavailable — show rule-based clinical summary as fallback
      setState(() => _aiSummary = _buildRuleBasedSummary());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('AI unavailable. Showing rule-based analysis.'),
          ),
        );
      }
      return;
    }

    setState(() => _isGeneratingSummary = true);

    try {
      final logs = {
        'vitals': _vitals
            .take(15)
            .map(
              (v) => {
                'type': v.vitalType,
                'value': v.value,
                'date': v.recordedAt,
              },
            )
            .toList(),
        'glucose': _glucoseLogs
            .take(15)
            .map(
              (g) => {
                'type': g.glucoseType,
                'value': g.value,
                'date': g.recordedAt,
              },
            )
            .toList(),
      };
      final summary = await aiService.getMonitoringSummary(jsonEncode(logs));
      if (summary != null && mounted) {
        setState(() => _aiSummary = summary);
      } else if (mounted) {
        // AI call failed — fall back to rule-based summary
        setState(() => _aiSummary = _buildRuleBasedSummary());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('AI analysis failed. Showing rule-based analysis.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingSummary = false);
    }
  }

  /// Builds a [StructuredMonitoringSummary] using local threshold rules when
  /// the AI service is unavailable or returns no result.
  StructuredMonitoringSummary _buildRuleBasedSummary() {
    final flags = <String>[];
    final actions = <String>[];

    // ── Glucose analysis ──
    final recentGlucose = _glucoseLogs.take(5).toList();
    final highGlucose = recentGlucose
        .where(
          (g) =>
              HealthMonitoringRules.flagGlucose(g.glucoseType, g.value) != null,
        )
        .toList();
    if (highGlucose.length >= 2) {
      flags.add(
        'Elevated ${highGlucose.first.glucoseType} glucose trend over recent readings',
      );
      actions.add(
        'Consider reviewing insulin dosage compliance and dietary intake',
      );
    } else if (highGlucose.length == 1) {
      flags.add(
        'One abnormal glucose reading (${highGlucose.first.value.toStringAsFixed(0)} mg/dL ${highGlucose.first.glucoseType})',
      );
    }

    // ── Blood pressure analysis ──
    final bpVitals = _vitals
        .where((v) => v.vitalType == 'blood_pressure')
        .take(5)
        .toList();
    final highBp = bpVitals
        .where(
          (v) =>
              HealthMonitoringRules.isBpSystolicHigh(v.value) ||
              (v.value2 != null &&
                  HealthMonitoringRules.isBpDiastolicHigh(v.value2!)),
        )
        .toList();
    if (highBp.length >= 2) {
      flags.add('Persistently elevated blood pressure in recent readings');
      actions.add('Review antihypertensive medication and sodium intake');
    } else if (highBp.length == 1) {
      flags.add(
        'One elevated blood pressure reading (${highBp.first.value.toStringAsFixed(0)}/${highBp.first.value2?.toStringAsFixed(0) ?? '?'} mmHg)',
      );
    }

    // ── Pulse analysis ──
    final pulseVitals = _vitals
        .where((v) => v.vitalType == 'pulse')
        .take(5)
        .toList();
    final abnormalPulse = pulseVitals
        .where((v) => HealthMonitoringRules.flagVital('pulse', v.value) != null)
        .toList();
    if (abnormalPulse.isNotEmpty) {
      flags.add(
        'Abnormal pulse rate detected (${abnormalPulse.first.value.toStringAsFixed(0)} bpm)',
      );
      actions.add('Monitor resting heart rate; consider ECG if persistent');
    }

    // ── SpO2 analysis ──
    final spo2Vitals = _vitals
        .where((v) => v.vitalType == 'spo2')
        .take(3)
        .toList();
    final lowSpo2 = spo2Vitals
        .where((v) => HealthMonitoringRules.isSpo2Low(v.value))
        .toList();
    if (lowSpo2.isNotEmpty) {
      flags.add(
        'Low SpO2 detected (${lowSpo2.first.value.toStringAsFixed(0)}%)',
      );
      actions.add(
        'Assess respiratory status; consider supplemental oxygen evaluation',
      );
    }

    final vitalsCount = _vitals.length;
    final glucoseCount = _glucoseLogs.length;

    final String trend;
    if (flags.isEmpty) {
      trend =
          'All $vitalsCount vital(s) and $glucoseCount glucose reading(s) are within normal range. No immediate concerns detected.';
    } else {
      trend =
          'Rule-based analysis of $vitalsCount vital(s) and $glucoseCount glucose reading(s). ${flags.length} concern(s) flagged — clinical review recommended.';
    }

    if (flags.isNotEmpty && actions.isEmpty) {
      actions.add('Review flagged readings against full patient history');
    }

    return StructuredMonitoringSummary(
      trendSummary: trend,
      flaggedChanges: flags,
      attentionItems: actions,
    );
  }

  // ── Manual Entry Dialogs ──
  void _showAddVitalDialog() {
    String vitalType = 'blood_pressure';
    final valueCtrl = TextEditingController();
    final value2Ctrl = TextEditingController();
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
              title: const Text('Add Vital'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: vitalType,
                      items:
                          [
                                'blood_pressure',
                                'pulse',
                                'temperature',
                                'spo2',
                                'weight',
                                'height',
                              ]
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    t.replaceAll('_', ' ').toUpperCase(),
                                  ),
                                ),
                              )
                              .toList(),
                      onChanged: (v) =>
                          setDlgState(() => vitalType = v ?? 'blood_pressure'),
                      decoration: const InputDecoration(
                        labelText: 'Vital Type',
                      ),
                    ),
                    TextField(
                      controller: valueCtrl,
                      decoration: const InputDecoration(labelText: 'Value'),
                      keyboardType: TextInputType.number,
                    ),
                    if (vitalType == 'blood_pressure')
                      TextField(
                        controller: value2Ctrl,
                        decoration: const InputDecoration(
                          labelText: 'Diastolic',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final val = double.tryParse(valueCtrl.text);
                    if (val == null) return;
                    final val2 = double.tryParse(value2Ctrl.text);
                    final units = {
                      'blood_pressure': 'mmHg',
                      'pulse': 'bpm',
                      'temperature': '°C',
                      'spo2': '%',
                      'weight': 'kg',
                      'height': 'cm',
                    };
                    await DatabaseHelper.instance.insertVital(
                      PatientVital(
                        patientId: widget.patientId,
                        vitalType: vitalType,
                        value: val,
                        value2: val2,
                        unit: units[vitalType] ?? '',
                        recordedAt: DateTime.now().toIso8601String(),
                        reviewStatus: 'reviewed',
                        notes: notesCtrl.text.isEmpty ? null : notesCtrl.text,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadAll();
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddGlucoseDialog() {
    String glucoseType = 'fasting';
    final valueCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
              title: const Text('Add Glucose Reading'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: glucoseType,
                      items: ['fasting', 'postprandial', 'random']
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(t.toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setDlgState(() => glucoseType = v ?? 'fasting'),
                      decoration: const InputDecoration(labelText: 'Type'),
                    ),
                    TextField(
                      controller: valueCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Value (mg/dL)',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final val = double.tryParse(valueCtrl.text);
                    if (val == null) return;
                    await DatabaseHelper.instance.insertGlucoseLog(
                      BloodGlucoseLog(
                        patientId: widget.patientId,
                        glucoseType: glucoseType,
                        value: val,
                        recordedAt: DateTime.now().toIso8601String(),
                        reviewStatus: 'reviewed',
                        notes: notesCtrl.text.isEmpty ? null : notesCtrl.text,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadAll();
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddInsulinDialog() {
    String insulinType = 'basal';
    final doseCtrl = TextEditingController();
    final brandCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
              title: const Text('Add Insulin Dose'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: insulinType,
                      items: ['basal', 'bolus', 'mixed', 'other']
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(t.toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setDlgState(() => insulinType = v ?? 'basal'),
                      decoration: const InputDecoration(labelText: 'Type'),
                    ),
                    TextField(
                      controller: doseCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dose (units)',
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    TextField(
                      controller: brandCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Brand (optional)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final dose = double.tryParse(doseCtrl.text);
                    if (dose == null) return;
                    await DatabaseHelper.instance.insertInsulinLog(
                      InsulinLog(
                        patientId: widget.patientId,
                        insulinType: insulinType,
                        dose: dose,
                        brandName: brandCtrl.text.isEmpty
                            ? null
                            : brandCtrl.text,
                        recordedAt: DateTime.now().toIso8601String(),
                        reviewStatus: 'reviewed',
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadAll();
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddReminderDialog() {
    String reminderType = 'medication';
    final titleCtrl = TextEditingController();
    DateTime scheduledDate = DateTime.now().add(const Duration(hours: 1));

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
              title: const Text('Add Health Reminder'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: reminderType,
                      items: const [
                        DropdownMenuItem(
                          value: 'medication',
                          child: Text('Medication'),
                        ),
                        DropdownMenuItem(
                          value: 'insulin',
                          child: Text('Insulin'),
                        ),
                        DropdownMenuItem(
                          value: 'glucose_check',
                          child: Text('Glucose Check'),
                        ),
                        DropdownMenuItem(
                          value: 'bp_check',
                          child: Text('BP Check'),
                        ),
                        DropdownMenuItem(
                          value: 'follow_up',
                          child: Text('Follow-Up'),
                        ),
                        DropdownMenuItem(
                          value: 'custom',
                          child: Text('Custom'),
                        ),
                      ],
                      onChanged: (v) =>
                          setDlgState(() => reminderType = v ?? 'medication'),
                      decoration: const InputDecoration(
                        labelText: 'Reminder Type',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Title / Description',
                      ),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Date & Time: ${scheduledDate.toString().substring(0, 16)}',
                        style: const TextStyle(fontSize: 14),
                      ),
                      trailing: const Icon(Icons.calendar_today, size: 18),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: scheduledDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                        );
                        if (picked != null) {
                          setDlgState(
                            () => scheduledDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              scheduledDate.hour,
                              scheduledDate.minute,
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (titleCtrl.text.trim().isEmpty) return;

                    final isOffline = await SettingsService.isOfflineMode();
                    if (!isOffline) {
                      try {
                        final repo = ApiReminderRepository();
                        await repo.createReminder({
                          'patient_id': widget.patientId,
                          'reminder_type': reminderType,
                          'title': titleCtrl.text.trim(),
                          'scheduled_at': scheduledDate.toIso8601String(),
                        });
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Failed to sync reminder: $e'),
                            ),
                          );
                        }
                      }
                    }

                    await DatabaseHelper.instance.insertHealthReminder(
                      HealthReminder(
                        patientId: widget.patientId,
                        reminderType: reminderType,
                        title: titleCtrl.text.trim(),
                        scheduledAt: scheduledDate.toIso8601String(),
                        status: 'pending',
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _loadAll();
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ── Review Helpers ──
  Widget _statusChipWidget(String status) {
    switch (status) {
      case 'reviewed':
        return StatusChip.success('REVIEWED');
      case 'flagged':
        return StatusChip.error('FLAGGED');
      case 'ignored':
        return StatusChip.info('IGNORED');
      default:
        return StatusChip.warning('UNREVIEWED');
    }
  }

  // ── Vitals Tab ──
  Widget _buildAiPanel() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        0,
      ),
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdBorder,
          side: BorderSide(color: AppColors.secondary.withValues(alpha: 0.3)),
        ),
        color: AppColors.secondary.withValues(alpha: 0.06),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome,
                    color: AppColors.secondary,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Expanded(
                    child: Text(
                      'AI Health Insights',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.secondary,
                        fontSize: 16,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_aiSummary == null && !_isGeneratingSummary)
                    GhostButton(
                      onPressed: _generateTrendSummary,
                      icon: Icons.analytics,
                      text: 'Generate',
                    )
                  else if (_isGeneratingSummary)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              if (_aiSummary != null) ...[
                const SizedBox(height: AppSpacing.sm),
                const Divider(height: 1),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _aiSummary!.trendSummary,
                  style: const TextStyle(fontSize: 13),
                  softWrap: true,
                ),
                if (_aiSummary!.flaggedChanges.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'Flags',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                      fontSize: 13,
                    ),
                  ),
                  ..._aiSummary!.flaggedChanges.map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '• $f',
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 12,
                        ),
                        softWrap: true,
                      ),
                    ),
                  ),
                ],
                if (_aiSummary!.attentionItems.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'Action Items',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  ..._aiSummary!.attentionItems.map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '• $a',
                        style: const TextStyle(fontSize: 12),
                        softWrap: true,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVitalsTab() {
    final vitalsList = ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _vitals.length,
      itemBuilder: (ctx, i) {
        final v = _vitals[i];
        final flag = HealthMonitoringRules.flagVital(
          v.vitalType,
          v.value,
          value2: v.value2,
        );
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            color: flag != null ? AppColors.errorBg : null,
            child: ListTile(
              leading: Icon(
                v.vitalType == 'blood_pressure'
                    ? Icons.favorite
                    : v.vitalType == 'pulse'
                    ? Icons.monitor_heart
                    : v.vitalType == 'spo2'
                    ? Icons.air
                    : Icons.thermostat,
                color: flag != null ? AppColors.error : AppColors.primary,
              ),
              title: Text(
                '${v.vitalType.replaceAll('_', ' ').toUpperCase()}: ${v.value.toStringAsFixed(0)}${v.value2 != null ? '/${v.value2!.toStringAsFixed(0)}' : ''} ${v.unit}',
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    v.recordedAt.split('T').first,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (flag != null)
                    Text(
                      '⚠ $flag',
                      style: const TextStyle(
                        color: AppColors.error,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (v.sourceType == 'patient_app')
                    const Text(
                      '📱 Patient submitted',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _statusChipWidget(v.reviewStatus),
                  if (v.reviewStatus == 'unreviewed')
                    PopupMenuButton<String>(
                      onSelected: (val) async {
                        await DatabaseHelper.instance.updateVitalReviewStatus(
                          v.id!,
                          val,
                        );
                        _loadAll();
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'reviewed',
                          child: Text('Mark Reviewed'),
                        ),
                        const PopupMenuItem(
                          value: 'flagged',
                          child: Text('Flag'),
                        ),
                        const PopupMenuItem(
                          value: 'ignored',
                          child: Text('Ignore'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return Column(
      children: [
        _buildAiPanel(),
        Expanded(
          child: _vitals.isEmpty
              ? const EmptyStateCard(
                  icon: Icons.monitor_heart,
                  title: 'No vitals',
                  message: 'No vitals recorded yet.',
                )
              : vitalsList,
        ),
      ],
    );
  }

  // ── Glucose Tab ──
  Widget _buildGlucoseTab() {
    if (_glucoseLogs.isEmpty) {
      return const EmptyStateCard(
        icon: Icons.bloodtype,
        title: 'No glucose logs',
        message: 'No glucose logs recorded yet.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _glucoseLogs.length,
      itemBuilder: (ctx, i) {
        final g = _glucoseLogs[i];
        final flag = HealthMonitoringRules.flagGlucose(g.glucoseType, g.value);
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            color: flag != null ? AppColors.errorBg : null,
            child: ListTile(
              leading: Icon(
                Icons.bloodtype,
                color: flag != null ? AppColors.error : AppColors.primary,
              ),
              title: Text(
                '${g.glucoseType.toUpperCase()}: ${g.value.toStringAsFixed(0)} mg/dL',
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.recordedAt.split('T').first,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (flag != null)
                    Text(
                      '⚠ $flag',
                      style: const TextStyle(
                        color: AppColors.error,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (g.sourceType == 'patient_app')
                    const Text(
                      '📱 Patient submitted',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.secondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _statusChipWidget(g.reviewStatus),
                  if (g.reviewStatus == 'unreviewed')
                    PopupMenuButton<String>(
                      onSelected: (val) async {
                        await DatabaseHelper.instance.updateGlucoseReviewStatus(
                          g.id!,
                          val,
                        );
                        _loadAll();
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'reviewed',
                          child: Text('Mark Reviewed'),
                        ),
                        const PopupMenuItem(
                          value: 'flagged',
                          child: Text('Flag'),
                        ),
                        const PopupMenuItem(
                          value: 'ignored',
                          child: Text('Ignore'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Insulin Tab ──
  Widget _buildInsulinTab() {
    if (_insulinLogs.isEmpty) {
      return const EmptyStateCard(
        icon: Icons.medical_services,
        title: 'No insulin logs',
        message: 'No insulin logs recorded yet.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _insulinLogs.length,
      itemBuilder: (ctx, i) {
        final log = _insulinLogs[i];
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(
                Icons.medical_services,
                color: AppColors.primary,
              ),
              title: Text(
                '${log.insulinType.toUpperCase()}: ${log.dose.toStringAsFixed(1)} units',
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    log.recordedAt.split('T').first,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (log.brandName != null)
                    Text(
                      'Brand: ${log.brandName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
              trailing: _statusChipWidget(log.reviewStatus),
            ),
          ),
        );
      },
    );
  }

  // ── Reminders Tab ──
  Widget _buildRemindersTab() {
    if (_reminders.isEmpty) {
      return const EmptyStateCard(
        icon: Icons.notifications_active,
        title: 'No reminders',
        message: 'No health reminders found.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _reminders.length,
      itemBuilder: (ctx, i) {
        final r = _reminders[i];
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(
                r.reminderType == 'medication'
                    ? Icons.medication
                    : r.reminderType == 'glucose_check'
                    ? Icons.bloodtype
                    : Icons.notifications,
                color: AppColors.secondary,
              ),
              title: Text(
                r.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
              subtitle: Text(
                '${r.reminderType.replaceAll('_', ' ')} | ${r.scheduledAt.split('T').first}',
                style: const TextStyle(color: AppColors.textSecondary),
                overflow: TextOverflow.ellipsis,
              ),
              trailing: (r.status == 'completed' || r.status == 'dismissed')
                  ? StatusChip(
                      label: r.status.toUpperCase(),
                      color: r.status == 'completed'
                          ? AppColors.success
                          : AppColors.textTertiary,
                      backgroundColor: r.status == 'completed'
                          ? AppColors.successBg
                          : AppColors.surface,
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusChip.warning(r.status.toUpperCase()),
                        PopupMenuButton<String>(
                          onSelected: (val) async {
                            final isOffline =
                                await SettingsService.isOfflineMode();
                            if (val == 'complete') {
                              if (!isOffline && r.id != null) {
                                try {
                                  final repo = ApiReminderRepository();
                                  await repo.completeReminder(r.id!);
                                } catch (e) {
                                  // Keep the local status update available when the remote update fails.
                                }
                              }
                              r.status = 'completed';
                              await DatabaseHelper.instance
                                  .updateHealthReminder(r);
                            } else if (val == 'dismiss') {
                              if (!isOffline && r.id != null) {
                                try {
                                  final repo = ApiReminderRepository();
                                  await repo.dismissReminder(r.id!);
                                } catch (e) {
                                  // Keep the local status update available when the remote update fails.
                                }
                              }
                              r.status = 'dismissed';
                              await DatabaseHelper.instance
                                  .updateHealthReminder(r);
                            }
                            _loadAll();
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'complete',
                              child: Text('Complete'),
                            ),
                            const PopupMenuItem(
                              value: 'dismiss',
                              child: Text('Dismiss'),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget tabView = _isLoading
        ? const Center(child: CircularProgressIndicator())
        : TabBarView(
            controller: _tabController,
            children: [
              _buildVitalsTab(),
              _buildGlucoseTab(),
              _buildInsulinTab(),
              _buildRemindersTab(),
            ],
          );

    return Scaffold(
      appBar: widget.isEmbedded
          ? null
          : AppBar(
              title: Text('Monitoring: ${widget.patientName}'),
              actions: _buildActions(),
              bottom: TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(icon: Icon(Icons.monitor_heart), text: 'Vitals'),
                  Tab(icon: Icon(Icons.bloodtype), text: 'Glucose'),
                  Tab(icon: Icon(Icons.medical_services), text: 'Insulin'),
                  Tab(
                    icon: Icon(Icons.notifications_active),
                    text: 'Reminders',
                  ),
                ],
              ),
            ),
      body: widget.isEmbedded
          ? Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TabBar(
                        controller: _tabController,
                        labelColor: AppColors.primary,
                        unselectedLabelColor: AppColors.textSecondary,
                        isScrollable: true,
                        tabs: const [
                          Tab(text: 'Vitals'),
                          Tab(text: 'Glucose'),
                          Tab(text: 'Insulin'),
                          Tab(text: 'Reminders'),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: _buildActions(),
                    ),
                  ],
                ),
                Expanded(child: tabView),
              ],
            )
          : tabView,
    );
  }

  List<Widget> _buildActions() {
    return [
      PopupMenuButton<String>(
        icon: widget.isEmbedded
            ? const Icon(Icons.add, color: AppColors.primary)
            : const Icon(Icons.add),
        onSelected: (val) {
          switch (val) {
            case 'vital':
              _showAddVitalDialog();
              break;
            case 'glucose':
              _showAddGlucoseDialog();
              break;
            case 'insulin':
              _showAddInsulinDialog();
              break;
            case 'reminder':
              _showAddReminderDialog();
              break;
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'vital', child: Text('Add Vital')),
          const PopupMenuItem(value: 'glucose', child: Text('Add Glucose')),
          const PopupMenuItem(value: 'insulin', child: Text('Add Insulin')),
          const PopupMenuItem(value: 'reminder', child: Text('Add Reminder')),
        ],
      ),
      if (kDebugMode)
        IconButton(
          icon: Icon(
            Icons.add_to_queue,
            color: widget.isEmbedded ? AppColors.primary : null,
          ),
          tooltip: 'Simulate Patient Log',
          onPressed: _simulatePatientVital,
        ),
    ];
  }
}
