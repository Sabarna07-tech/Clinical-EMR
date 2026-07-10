import 'package:clinic_domain/models/appointment.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/appointment_provider.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

class AppointmentRequestInboxScreen extends StatefulWidget {
  const AppointmentRequestInboxScreen({super.key});

  @override
  State<AppointmentRequestInboxScreen> createState() =>
      _AppointmentRequestInboxScreenState();
}

class _AppointmentRequestInboxScreenState
    extends State<AppointmentRequestInboxScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isProcessing = false;
  // Bumped after approve/reject to force AsyncStateView to remount (and
  // therefore refetch), since it otherwise only refetches on its own internal
  // Retry tap.
  int _refreshGeneration = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<List<Appointment>> _fetchAppointments() async {
    final provider = context.read<AppointmentProvider>();
    await provider.loadAppointments();
    // loadAppointments() already catches its own failures into a friendly
    // provider.error message rather than rethrowing; surface it here so
    // AsyncStateView's error+retry path is reachable instead of the screen
    // silently showing an empty inbox indistinguishable from "no requests".
    if (provider.error != null) {
      throw Exception(provider.error);
    }
    return provider.appointments;
  }

  Future<void> _approve(Appointment appointment) async {
    if (_isProcessing || appointment.id == null) return;
    setState(() => _isProcessing = true);

    final ok = await context.read<AppointmentProvider>().approveAppointment(
      appointment.id.toString(),
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _refreshGeneration++;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Request approved' : 'Failed to approve request'),
        ),
      );
    }
  }

  Future<void> _reject(Appointment appointment) async {
    if (_isProcessing || appointment.id == null) return;
    setState(() => _isProcessing = true);

    final ok = await context.read<AppointmentProvider>().rejectAppointment(
      appointment.id.toString(),
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _refreshGeneration++;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ok ? 'Request rejected' : 'Failed to reject request'),
        ),
      );
    }
  }

  Widget _statusChip(String status) {
    switch (status) {
      case 'pending':
        return StatusChip.warning('PENDING');
      case 'approved':
        return StatusChip.success('APPROVED');
      case 'rejected':
        return StatusChip.error('REJECTED');
      default:
        return StatusChip.info(status.toUpperCase());
    }
  }

  Widget _buildRequestCard(
    Appointment appointment, {
    required bool showActions,
  }) {
    return DashboardCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.secondary.withValues(alpha: 0.12),
                  foregroundColor: AppColors.secondary,
                  child: const Icon(Icons.person_outline),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Patient ${appointment.patientId}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${appointment.appointmentDate} • ${appointment.appointmentTime}',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                _statusChip(appointment.status),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              appointment.reason?.isNotEmpty == true
                  ? appointment.reason!
                  : 'General consultation',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (showActions) ...[
              const SizedBox(height: AppSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SecondaryButton(
                    onPressed: _isProcessing
                        ? null
                        : () => _reject(appointment),
                    text: 'Reject',
                    isFullWidth: false,
                    foregroundColor: AppColors.error,
                    sideColor: AppColors.errorBg,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  PrimaryButton(
                    onPressed: _isProcessing
                        ? null
                        : () => _approve(appointment),
                    text: 'Approve',
                    isFullWidth: false,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tab-label counts only: kept on `watch` so they track the provider's
    // already-loaded state live. The body's loading/error/success rendering
    // is owned separately by AsyncStateView below.
    final provider = context.watch<AppointmentProvider>();
    final pendingCount = provider.appointments
        .where((item) => item.status == 'pending')
        .length;
    final processedCount = provider.appointments
        .where((item) => item.status == 'approved' || item.status == 'rejected')
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointment Requests'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Pending ($pendingCount)'),
            Tab(text: 'Processed ($processedCount)'),
          ],
        ),
      ),
      body: AsyncStateView<List<Appointment>>(
        key: ValueKey(_refreshGeneration),
        fetch: _fetchAppointments,
        errorMessage: 'Could not load appointment requests. Please try again.',
        // A non-empty overall list can still have one empty tab (e.g. no
        // processed requests yet) — that per-tab emptiness is handled inside
        // the builder below, not by AsyncStateView's own empty check.
        isEmpty: (_) => false,
        builder: (context, appointments) {
          final pending = appointments
              .where((item) => item.status == 'pending')
              .toList(growable: false);
          final processed = appointments
              .where((item) => item.status == 'approved' || item.status == 'rejected')
              .toList(growable: false);

          return TabBarView(
            controller: _tabController,
            children: [
              pending.isEmpty
                  ? const EmptyStateCard(
                      icon: Icons.inbox,
                      title: 'No Requests',
                      message: 'No pending appointment requests',
                    )
                  : RefreshIndicator(
                      onRefresh: () async =>
                          setState(() => _refreshGeneration++),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: pending.length,
                        separatorBuilder: (_, index) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, index) => _buildRequestCard(
                          pending[index],
                          showActions: true,
                        ),
                      ),
                    ),
              processed.isEmpty
                  ? const EmptyStateCard(
                      icon: Icons.check_circle,
                      title: 'No History',
                      message: 'No processed appointment requests',
                    )
                  : RefreshIndicator(
                      onRefresh: () async =>
                          setState(() => _refreshGeneration++),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: processed.length,
                        separatorBuilder: (_, index) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, index) => _buildRequestCard(
                          processed[index],
                          showActions: false,
                        ),
                      ),
                    ),
            ],
          );
        },
      ),
    );
  }
}
