import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/shimmer_loading.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';
import 'log_vitals_screen.dart';
import 'doctor_discovery_screen.dart';
import 'patient_records_screen.dart';
import 'request_ambulance_screen.dart';
import '../widgets/my_queue_token_card.dart';
import '../widgets/next_appointment_card.dart';
import '../widgets/quick_action_tile.dart';

class HomeDashboardScreen extends StatelessWidget {
  const HomeDashboardScreen({super.key});

  String _greetingByTime() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    if (hour < 21) return 'Good evening';
    return 'Hello';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();
    final patientName = provider.patient?.name ?? 'Patient';

    if (provider.isLoading) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: const [
          ShimmerLoading(height: 28, width: 180),
          SizedBox(height: AppSpacing.xxs),
          ShimmerLoading(height: 20, width: 220),
          SizedBox(height: AppSpacing.lg),
          ShimmerLoading(height: 96),
          SizedBox(height: AppSpacing.lg),
          ShimmerLoading(height: 24, width: 140),
          SizedBox(height: AppSpacing.sm),
          ShimmerLoading(height: 160),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: provider.loadDashboard,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            '${_greetingByTime()},',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Hello, $patientName',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          const MyQueueTokenCard(),

          if (provider.nextAppointment != null)
            NextAppointmentCard(appointment: provider.nextAppointment!)
          else
            const EmptyStateCard(
              icon: Icons.event_busy,
              title: 'No Upcoming Appointment',
              message: 'Book your next appointment in a few taps.',
            ),

          const SizedBox(height: AppSpacing.lg),
          Text('Quick Actions', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.sm),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: AppSpacing.sm,
            crossAxisSpacing: AppSpacing.sm,
            childAspectRatio: 1.3,
            children: [
              QuickActionTile(
                title: 'Ambulance',
                icon: Icons.emergency,
                iconColor: AppColors.error,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RequestAmbulanceScreen(),
                    ),
                  );
                },
              ),
              QuickActionTile(
                title: 'Book Appointment',
                icon: Icons.calendar_month,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DoctorDiscoveryScreen(),
                    ),
                  );
                },
              ),
              QuickActionTile(
                title: 'Upload Report',
                icon: Icons.upload_file,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PatientRecordsScreen(),
                    ),
                  );
                },
              ),
              QuickActionTile(
                title: 'Log Vitals',
                icon: Icons.monitor_heart,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const LogVitalsScreen(),
                    ),
                  );
                },
              ),
              QuickActionTile(
                title: 'My Prescriptions',
                icon: Icons.medication,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const PatientRecordsScreen(
                        initialFilter: 'prescription_copy',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.lg),
          Text(
            'Recent Health Reminders',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          ...provider.reminders.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: ListItemCard(
                animate: true,
                index: entry.key,
                leading: Container(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: AppColors.secondary.withValues(alpha: 0.12),
                    borderRadius: AppRadius.mdBorder,
                  ),
                  child: const Icon(
                    Icons.notifications_active,
                    color: AppColors.secondary,
                  ),
                ),
                title: entry.value.titleEn,
                subtitle: entry.value.bodyEn,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
