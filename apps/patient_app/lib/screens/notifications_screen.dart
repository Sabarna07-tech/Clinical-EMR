import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: provider.reminders.isEmpty
          ? const EmptyStateCard(
              icon: Icons.notifications_none,
              title: 'No new notifications',
              message: 'Reminders about appointments and follow-ups appear here.',
            )
          : ListView.builder(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: provider.reminders.length,
              itemBuilder: (context, index) {
                final reminder = provider.reminders[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: ListItemCard(
                    animate: true,
                    index: index,
                    leading: const Icon(Icons.notifications, color: AppColors.primary),
                    title: reminder.titleEn,
                    subtitle: reminder.bodyEn,
                  ),
                );
              },
            ),
    );
  }
}
