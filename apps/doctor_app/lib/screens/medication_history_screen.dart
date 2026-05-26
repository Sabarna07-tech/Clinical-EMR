import 'package:flutter/material.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../services/database_helper.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_radius.dart';
import '../widgets/common/cards.dart';

class MedicationHistoryScreen extends StatefulWidget {
  final String patientId;
  final String patientName;

  const MedicationHistoryScreen({
    super.key,
    required this.patientId,
    required this.patientName,
  });

  @override
  State<MedicationHistoryScreen> createState() => _MedicationHistoryScreenState();
}

class _MedicationHistoryScreenState extends State<MedicationHistoryScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _medicationHistory = []; // Maps: {'date': '2023-...', 'medicine': Medicine}

  @override
  void initState() {
    super.initState();
    _loadMedications();
  }

  Future<void> _loadMedications() async {
    try {
      final visits = await DatabaseHelper.instance.getVisitsForPatient(widget.patientId);
      final List<Map<String, dynamic>> history = [];

      for (var visit in visits) {
        final meds = await DatabaseHelper.instance.getMedicinesForVisit(visit.visitId!);
        for (var med in meds) {
          history.add({
            'date': visit.date,
            'medicine': med,
            'visitId': visit.visitId,
          });
        }
      }

      // Sort by date descending
      history.sort((a, b) => b['date'].compareTo(a['date']));

      setState(() {
        _medicationHistory = history;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load medication history: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.patientName} - Medication History'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _medicationHistory.isEmpty
              ? const Center(
                  child: Text(
                    'No past medications found.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: _medicationHistory.length,
                  itemBuilder: (context, index) {
                    final entry = _medicationHistory[index];
                    final String dateStr = (entry['date'] as String).split('T').first;
                    final Medicine med = entry['medicine'] as Medicine;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: DashboardCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          title: Text(
                            med.medicineName,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${med.dosage} | ${med.frequency} | ${med.duration}'),
                              if (med.instructions != null && med.instructions!.isNotEmpty)
                                Text('Instructions: ${med.instructions}'),
                            ],
                          ),
                          isThreeLine: true,
                          trailing: Text(
                            dateStr,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
