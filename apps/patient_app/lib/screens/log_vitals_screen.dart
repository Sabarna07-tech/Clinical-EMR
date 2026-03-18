import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';

class LogVitalsScreen extends StatefulWidget {
  const LogVitalsScreen({super.key});

  @override
  State<LogVitalsScreen> createState() => _LogVitalsScreenState();
}

class _LogVitalsScreenState extends State<LogVitalsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _systolicController = TextEditingController();
  final _diastolicController = TextEditingController();
  final _glucoseController = TextEditingController();
  final _weightController = TextEditingController();

  @override
  void dispose() {
    _systolicController.dispose();
    _diastolicController.dispose();
    _glucoseController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Log Vitals')),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.md),
        child: FilledButton(
          onPressed: provider.isLoggingVitals
              ? null
              : () => _saveVitals(context),
          child: provider.isLoggingVitals
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save Vitals'),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Form(
          key: _formKey,
          child: DashboardCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Track today\'s health metrics',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Blood Pressure (mmHg)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _systolicController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Systolic',
                          hintText: '120',
                        ),
                        validator: _requiredNumber,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextFormField(
                        controller: _diastolicController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Diastolic',
                          hintText: '80',
                        ),
                        validator: _requiredNumber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _glucoseController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Blood Glucose (mg/dL)',
                    hintText: '95',
                  ),
                  validator: _requiredNumber,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _weightController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Body Weight (kg)',
                    hintText: '68.5',
                  ),
                  validator: _requiredNumber,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _requiredNumber(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Required';
    }

    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed <= 0) {
      return 'Enter a valid number';
    }

    return null;
  }

  Future<void> _saveVitals(BuildContext context) async {
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) {
      return;
    }

    final provider = context.read<PatientDashboardProvider>();
    final patientId = provider.patient?.patientId ?? '101';

    final systolic = double.parse(_systolicController.text.trim());
    final diastolic = double.parse(_diastolicController.text.trim());
    final glucose = double.parse(_glucoseController.text.trim());
    final weight = double.parse(_weightController.text.trim());
    final now = DateTime.now().toIso8601String();

    final readings = <PatientVital>[
      PatientVital(
        patientId: patientId,
        vitalType: 'blood_pressure',
        value: systolic,
        value2: diastolic,
        unit: 'mmHg',
        sourceType: 'patient_app',
        recordedAt: now,
        enteredBy: 'patient',
        reviewStatus: 'unreviewed',
      ),
      PatientVital(
        patientId: patientId,
        vitalType: 'blood_glucose',
        value: glucose,
        unit: 'mg/dL',
        sourceType: 'patient_app',
        recordedAt: now,
        enteredBy: 'patient',
        reviewStatus: 'unreviewed',
      ),
      PatientVital(
        patientId: patientId,
        vitalType: 'weight',
        value: weight,
        unit: 'kg',
        sourceType: 'patient_app',
        recordedAt: now,
        enteredBy: 'patient',
        reviewStatus: 'unreviewed',
      ),
    ];

    var allSaved = true;
    for (final vital in readings) {
      final saved = await provider.logVitalSign(vital);
      allSaved = allSaved && saved;
    }

    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          allSaved
              ? 'Vitals logged successfully.'
              : 'Unable to save all vitals. Please try again.',
        ),
      ),
    );

    if (allSaved) {
      Navigator.of(context).pop();
    }
  }
}
