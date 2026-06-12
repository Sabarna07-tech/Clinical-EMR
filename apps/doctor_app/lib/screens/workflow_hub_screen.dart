import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/appointment_provider.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'appointments_screen.dart';
import 'record_intake_center_screen.dart';
import 'follow_up_due_screen.dart';
import 'daily_summary_screen.dart';
import 'slot_management_screen.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'package:clinic_ui_widgets/widgets/common/animated_entrance.dart';

class WorkflowHubScreen extends StatefulWidget {
  const WorkflowHubScreen({super.key});

  @override
  State<WorkflowHubScreen> createState() => _WorkflowHubScreenState();
}

class _WorkflowHubScreenState extends State<WorkflowHubScreen> {
  int _pendingRequests = 0;
  int _pendingRecords = 0;
  int _unreviewedVitals = 0;
  int _todaysComms = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    final appointmentProvider = context.read<AppointmentProvider>();
    await appointmentProvider.refreshDashboardCounts();
    final req = appointmentProvider.pendingRequestCount;
    final rec = await DatabaseHelper.instance.getPendingInboundRecordCount();
    final vit = await DatabaseHelper.instance.getUnreviewedVitalsCount();
    final glc = await DatabaseHelper.instance.getUnreviewedGlucoseCount();
    final com = await DatabaseHelper.instance.getTodaysCommunicationCount();
    if (mounted) {
      setState(() {
        _pendingRequests = req;
        _pendingRecords = rec;
        _unreviewedVitals = vit + glc;
        _todaysComms = com;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final hasWorkflow =
        _pendingRequests > 0 ||
        _pendingRecords > 0 ||
        _unreviewedVitals > 0 ||
        _todaysComms > 0;

    return RefreshIndicator(
      onRefresh: _loadCounts,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!hasWorkflow) ...[
              const AnimatedEntrance(
                child: EmptyStateCard(
                  icon: Icons.check_circle_outline,
                  iconColor: AppColors.success,
                  title: 'All caught up!',
                  message: 'No pending workflow items right now.',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],

            const AnimatedEntrance(
              delay: Duration(milliseconds: 50),
              child: SectionHeader(title: 'Needs Attention'),
            ),
            _buildWorkflowItem(
              icon: Icons.inbox,
              color: Colors.orange,
              title: 'Appointment Requests',
              subtitle: 'Review and approve patient bookings',
              badge: _pendingRequests,
              priority: _pendingRequests > 0 ? 'HIGH' : null,
              onTap: () => _navigate(const AppointmentsScreen()),
              delay: const Duration(milliseconds: 100),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildWorkflowItem(
              icon: Icons.cloud_download,
              color: Colors.purple,
              title: 'Record Intake Center',
              subtitle: 'Review records uploaded by patients',
              badge: _pendingRecords,
              priority: _pendingRecords > 0 ? 'URGENT' : null,
              onTap: () => _navigate(const RecordIntakeCenterScreen()),
              delay: const Duration(milliseconds: 150),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildWorkflowItem(
              icon: Icons.replay,
              color: AppColors.error,
              title: 'Follow-Ups Due',
              subtitle: 'Patients requiring follow-up attention',
              badge: 0,
              priority: null,
              onTap: () => _navigate(const FollowUpDueScreen()),
              delay: const Duration(milliseconds: 200),
            ),

            const SizedBox(height: AppSpacing.xl),

            const AnimatedEntrance(
              delay: Duration(milliseconds: 250),
              child: SectionHeader(title: 'Management'),
            ),
            _buildWorkflowItem(
              icon: Icons.summarize,
              color: Colors.teal,
              title: 'Daily Summary',
              subtitle: 'View today\'s activity summary',
              badge: 0,
              priority: null,
              onTap: () => _navigate(const DailySummaryScreen()),
              delay: const Duration(milliseconds: 300),
            ),
            const SizedBox(height: AppSpacing.sm),
            _buildWorkflowItem(
              icon: Icons.schedule,
              color: Colors.green,
              title: 'Slot Management',
              subtitle: 'Manage availability and working hours',
              badge: 0,
              priority: null,
              onTap: () => _navigate(const SlotManagementScreen()),
              delay: const Duration(milliseconds: 350),
            ),

            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }

  void _navigate(Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    ).then((_) => _loadCounts());
  }

  Widget _buildWorkflowItem({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required int badge,
    String? priority,
    required VoidCallback onTap,
    Duration delay = Duration.zero,
  }) {
    return AnimatedEntrance(
      delay: delay,
      child: DashboardCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.15),
            child: Icon(icon, color: color),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (priority != null)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.sm),
                  child: StatusChip.warning(priority),
                ),
            ],
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          trailing: badge > 0
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: AppSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$badge',
                    style: const TextStyle(
                      color: AppColors.surface,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                )
              : const Icon(Icons.chevron_right, color: AppColors.textTertiary),
          onTap: onTap,
        ),
      ),
    );
  }
}
