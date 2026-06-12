import 'package:flutter/material.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'patient_monitoring_screen.dart';

/// Dashboard → "Monitoring Alerts" destination.
///
/// Lists every patient who has at least one unreviewed vital or glucose
/// reading, sorted by number of unreviewed items descending. Tapping a
/// row opens that patient's [PatientMonitoringScreen].
class MonitoringAlertsScreen extends StatefulWidget {
  const MonitoringAlertsScreen({super.key});

  @override
  State<MonitoringAlertsScreen> createState() => _MonitoringAlertsScreenState();
}

class _MonitoringAlertsScreenState extends State<MonitoringAlertsScreen> {
  List<Map<String, dynamic>> _patients = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final data = await DatabaseHelper.instance
        .getPatientsWithUnreviewedMonitoring();
    if (mounted) {
      setState(() {
        _patients = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Monitoring Alerts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _load,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _patients.isEmpty
          ? const Center(
              child: EmptyStateCard(
                icon: Icons.check_circle_outline,
                iconColor: AppColors.success,
                title: 'All clear!',
                message: 'No unreviewed monitoring entries at this time.',
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.all(AppSpacing.md),
                itemCount: _patients.length,
                itemBuilder: (ctx, i) {
                  final p = _patients[i];
                  final count = (p['count'] as num?)?.toInt() ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: DashboardCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.error.withValues(
                            alpha: 0.12,
                          ),
                          child: const Icon(
                            Icons.monitor_heart,
                            color: AppColors.error,
                          ),
                        ),
                        title: Text(
                          p['name'] as String? ?? 'Unknown',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '$count unreviewed reading${count == 1 ? '' : 's'}',
                          style: const TextStyle(
                            color: AppColors.error,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right,
                          color: AppColors.textTertiary,
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PatientMonitoringScreen(
                                patientId: p['patient_id'].toString(),
                                patientName: p['name'] as String? ?? 'Patient',
                              ),
                            ),
                          ).then((_) => _load());
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
