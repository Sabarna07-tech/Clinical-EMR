import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';

import '../services/api_telehealth_service.dart';
import 'telehealth_screen.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';

class PatientAppointmentsScreen extends StatelessWidget {
  const PatientAppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Appointments'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'Past'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _AppointmentsList(
              appointments: provider.upcomingAppointments,
              allowCancel: true,
              isCancelling: provider.isCancellingAppointment,
            ),
            _AppointmentsList(
              appointments: provider.pastAppointments,
              allowCancel: false,
              isCancelling: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _AppointmentsList extends StatelessWidget {
  const _AppointmentsList({
    required this.appointments,
    required this.allowCancel,
    required this.isCancelling,
  });

  final List<Appointment> appointments;
  final bool allowCancel;
  final bool isCancelling;

  @override
  Widget build(BuildContext context) {
    if (appointments.isEmpty) {
      return const Center(
        child: EmptyStateCard(
          icon: Icons.event_note,
          title: 'No appointments found',
          message: 'Your appointment timeline will appear here.',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemBuilder: (context, index) {
        final appointment = appointments[index];
        return _AppointmentCard(
          appointment: appointment,
          allowCancel: allowCancel,
          isCancelling: isCancelling,
        );
      },
      separatorBuilder: (_, index) => const SizedBox(height: AppSpacing.sm),
      itemCount: appointments.length,
    );
  }
}

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({
    required this.appointment,
    required this.allowCancel,
    required this.isCancelling,
  });

  final Appointment appointment;
  final bool allowCancel;
  final bool isCancelling;

  @override
  Widget build(BuildContext context) {
    final details = _doctorDetails(appointment.notes);

    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  details.doctorName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              _StatusChip(status: appointment.status),
            ],
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            details.specialty,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(Icons.calendar_today, size: 16),
              const SizedBox(width: AppSpacing.xs),
              Text(appointment.appointmentDate),
              const SizedBox(width: AppSpacing.md),
              const Icon(Icons.schedule, size: 16),
              const SizedBox(width: AppSpacing.xs),
              Text(_formatTime(appointment.appointmentTime)),
            ],
          ),
          if (appointment.status.toLowerCase() == 'booked') ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _joinTeleconsult(context, appointment),
                icon: const Icon(Icons.videocam, size: 18),
                label: const Text('Join video call'),
              ),
            ),
          ],
          if (allowCancel && appointment.status.toLowerCase() == 'booked') ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: isCancelling
                    ? null
                    : () => _confirmCancel(context, appointment),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmCancel(
    BuildContext context,
    Appointment appointment,
  ) async {
    final provider = context.read<PatientDashboardProvider>();
    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Cancel appointment?'),
          content: const Text(
            'Are you sure you want to cancel this appointment?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Yes, cancel'),
            ),
          ],
        );
      },
    );

    if (shouldCancel != true || !context.mounted) {
      return;
    }

    final cancelled = await provider.cancelAppointment(appointment);
    if (!context.mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cancelled
              ? 'Appointment cancelled successfully.'
              : 'Unable to cancel appointment right now.',
        ),
      ),
    );
  }

  _DoctorDetails _doctorDetails(String? notes) {
    if (notes == null || notes.trim().isEmpty) {
      return const _DoctorDetails('Assigned Doctor', 'General Medicine');
    }

    if (notes.contains('|')) {
      final parts = notes.split('|');
      if (parts.length >= 2) {
        return _DoctorDetails(parts[0].trim(), parts[1].trim());
      }
    }

    if (notes.contains('•')) {
      final parts = notes.split('•');
      if (parts.length >= 2) {
        return _DoctorDetails(parts[0].trim(), parts[1].trim());
      }
    }

    return _DoctorDetails(notes.trim(), 'General Medicine');
  }

  String _formatTime(String time24h) {
    final parts = time24h.split(':');
    if (parts.length != 2) {
      return time24h;
    }

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) {
      return time24h;
    }

    final period = hour >= 12 ? 'PM' : 'AM';
    final normalizedHour = hour % 12 == 0 ? 12 : hour % 12;
    final normalizedMinute = minute.toString().padLeft(2, '0');
    return '$normalizedHour:$normalizedMinute $period';
  }
}

  Future<void> _joinTeleconsult(
    BuildContext context,
    Appointment appointment,
  ) async {
    final appointmentId = appointment.id;
    if (appointmentId == null || appointmentId.isEmpty) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final session =
        await ApiTelehealthService().getSessionByAppointment(appointmentId);

    if (session == null || session['id'] == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No video session yet. The doctor starts the call.'),
        ),
      );
      return;
    }

    if (session['status'] == 'completed') {
      messenger.showSnackBar(
        const SnackBar(content: Text('This consultation has ended.')),
      );
      return;
    }

    await navigator.push(
      MaterialPageRoute(
        builder: (_) => TelehealthScreen(sessionId: session['id'].toString()),
      ),
    );
  }


class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    final color = switch (normalized) {
      'completed' => AppColors.success,
      'cancelled' => AppColors.error,
      _ => AppColors.info,
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.mdBorder,
      ),
      child: Text(
        _labelForStatus(normalized),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }

  String _labelForStatus(String status) {
    if (status.isEmpty) {
      return 'Unknown';
    }
    return '${status[0].toUpperCase()}${status.substring(1)}';
  }
}

class _DoctorDetails {
  const _DoctorDetails(this.doctorName, this.specialty);

  final String doctorName;
  final String specialty;
}
