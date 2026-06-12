import 'package:flutter/material.dart';
import '../services/analytics_service.dart';
import 'patient_details_screen.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';

class FollowUpDueScreen extends StatefulWidget {
  const FollowUpDueScreen({super.key});

  @override
  State<FollowUpDueScreen> createState() => _FollowUpDueScreenState();
}

class _FollowUpDueScreenState extends State<FollowUpDueScreen> {
  List<Map<String, dynamic>> _followUps = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await AnalyticsService.followUpDueList();
    if (mounted) {
      setState(() {
        _followUps = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Follow-Up Due')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _followUps.isEmpty
          ? const Center(
              child: Text(
                'No follow-ups due',
                style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
              ),
            )
          : ListView.builder(
              itemCount: _followUps.length,
              padding: const EdgeInsets.all(AppSpacing.md),
              itemBuilder: (_, i) {
                final f = _followUps[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: DashboardCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.warning.withValues(
                          alpha: 0.15,
                        ),
                        child: const Icon(
                          Icons.event_repeat,
                          color: AppColors.warning,
                        ),
                      ),
                      title: Text(
                        f['patient_name'] as String? ?? 'Unknown',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${f['appointment_date']} at ${f['appointment_time']}\n${f['patient_phone'] ?? ''}',
                      ),
                      isThreeLine: true,
                      trailing: const Icon(
                        Icons.arrow_forward_ios,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      onTap: () async {
                        final patientId = f['patient_id']?.toString();
                        final navigator = Navigator.of(context);
                        final patients = await DatabaseHelper.instance
                            .getAllPatients();
                        final match = patients.where(
                          (p) => p.patientId == patientId,
                        );
                        if (match.isNotEmpty && mounted) {
                          navigator.push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  PatientDetailsScreen(patient: match.first),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}
