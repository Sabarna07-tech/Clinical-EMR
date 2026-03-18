import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';

class NextAppointmentCard extends StatelessWidget {
  const NextAppointmentCard({super.key, required this.appointment});

  final Appointment appointment;

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      color: AppColors.primary,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_available, color: AppColors.textInverse),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Next Appointment',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(color: AppColors.textInverse),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${appointment.appointmentDate} at ${appointment.appointmentTime}',
            style: Theme.of(
              context,
            ).textTheme.headlineMedium?.copyWith(color: AppColors.textInverse),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            appointment.reason ?? 'General consultation',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textInverse.withValues(alpha: 0.9),
            ),
          ),
          if (appointment.notes != null && appointment.notes!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              appointment.notes!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textInverse.withValues(alpha: 0.85),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
