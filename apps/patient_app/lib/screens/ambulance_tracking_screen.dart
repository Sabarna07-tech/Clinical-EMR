import 'dart:async';

import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/ambulance_provider.dart';

/// Live trip tracking: status timeline, driver contact, ETA, location,
/// cancel, and a "Pay" hand-off once an invoice exists.
class AmbulanceTrackingScreen extends StatefulWidget {
  const AmbulanceTrackingScreen({super.key, required this.requestId});

  final String requestId;

  @override
  State<AmbulanceTrackingScreen> createState() =>
      _AmbulanceTrackingScreenState();
}

class _AmbulanceTrackingScreenState extends State<AmbulanceTrackingScreen> {
  Timer? _pollTimer;

  // The CAD lifecycle in display order.
  static const List<String> _timeline = [
    'requested',
    'assigned',
    'dispatched',
    'en_route_to_pickup',
    'arrived_at_pickup',
    'patient_loaded',
    'en_route_to_destination',
    'completed',
  ];

  static const Map<String, String> _labels = {
    'requested': 'Requested',
    'assigned': 'Ambulance assigned',
    'dispatched': 'Dispatched',
    'en_route_to_pickup': 'En route to pickup',
    'arrived_at_pickup': 'Arrived at pickup',
    'patient_loaded': 'Patient on board',
    'en_route_to_destination': 'En route to hospital',
    'completed': 'Completed',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    // Polling fallback for live updates (WebSocket relay is also available
    // via provider.trackingSocketUri for a future streaming upgrade).
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final provider = context.read<AmbulanceProvider>();
    await provider.refreshRequest(widget.requestId);
    await provider.loadTracking(widget.requestId);
    final request = provider.activeRequest;
    if (request != null && request.isTerminal) {
      _pollTimer?.cancel();
    }
  }

  Future<void> _cancel() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('Cancel ambulance?'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Reason'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Cancel trip'),
            ),
          ],
        );
      },
    );
    if (reason == null || reason.isEmpty) return;
    if (!mounted) return;
    final ok = await context.read<AmbulanceProvider>().cancel(widget.requestId, reason);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Trip cancelled' : 'Could not cancel')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AmbulanceProvider>();
    final request = provider.activeRequest;
    final tracking = provider.tracking;

    return Scaffold(
      appBar: AppBar(title: const Text('Track Ambulance')),
      body: request == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  _StatusHeader(request: request, tracking: tracking),
                  const SizedBox(height: AppSpacing.md),
                  _DriverCard(tracking: tracking),
                  const SizedBox(height: AppSpacing.md),
                  Text('Trip progress',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  _Timeline(
                    currentStatus: request.status,
                    timeline: _timeline,
                    labels: _labels,
                    cancelled: request.status == 'cancelled',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (request.status == 'completed' && request.invoiceId != null)
                    PrimaryButton(
                      text: 'Pay ₹${(request.finalFare ?? 0).toStringAsFixed(2)}',
                      icon: Icons.payment,
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Opening payment for this trip…'),
                          ),
                        );
                      },
                    )
                  else if (request.isActive)
                    SecondaryButton(
                      text: 'Cancel trip',
                      icon: Icons.close,
                      onPressed: _cancel,
                    ),
                ],
              ),
            ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.request, required this.tracking});

  final AmbulanceRequest request;
  final AmbulanceTracking? tracking;

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            request.status.replaceAll('_', ' ').toUpperCase(),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: request.status == 'cancelled'
                      ? AppColors.error
                      : AppColors.primary,
                ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text('${request.vehicleType} · ${request.requestType}',
              style: Theme.of(context).textTheme.bodyMedium),
          if (tracking?.etaMinutes != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('ETA ~ ${tracking!.etaMinutes!.toStringAsFixed(0)} min',
                style: Theme.of(context).textTheme.bodyMedium),
          ],
          if (tracking?.lat != null && tracking?.lng != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Location: ${tracking!.lat!.toStringAsFixed(4)}, ${tracking!.lng!.toStringAsFixed(4)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({required this.tracking});

  final AmbulanceTracking? tracking;

  @override
  Widget build(BuildContext context) {
    final driver = tracking?.driverName;
    if (driver == null || driver.isEmpty) {
      return const DashboardCard(
        child: Text('Waiting for a driver to be assigned…'),
      );
    }
    return DashboardCard(
      child: Row(
        children: [
          const CircleAvatar(child: Icon(Icons.person)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(driver, style: Theme.of(context).textTheme.titleSmall),
                if (tracking?.ambulanceRegistration != null)
                  Text(tracking!.ambulanceRegistration!,
                      style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          if (tracking?.driverPhone != null)
            IconButton(
              icon: const Icon(Icons.call, color: AppColors.success),
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Calling ${tracking!.driverPhone}…')),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({
    required this.currentStatus,
    required this.timeline,
    required this.labels,
    required this.cancelled,
  });

  final String currentStatus;
  final List<String> timeline;
  final Map<String, String> labels;
  final bool cancelled;

  @override
  Widget build(BuildContext context) {
    if (cancelled) {
      return DashboardCard(
        child: Row(
          children: const [
            Icon(Icons.cancel, color: AppColors.error),
            SizedBox(width: AppSpacing.sm),
            Text('Trip cancelled'),
          ],
        ),
      );
    }
    final currentIndex = timeline.indexOf(currentStatus);
    return Column(
      children: [
        for (var i = 0; i < timeline.length; i++)
          _TimelineRow(
            label: labels[timeline[i]] ?? timeline[i],
            done: i <= currentIndex,
            active: i == currentIndex,
            isLast: i == timeline.length - 1,
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.label,
    required this.done,
    required this.active,
    required this.isLast,
  });

  final String label;
  final bool done;
  final bool active;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = done ? AppColors.primary : AppColors.textSecondary;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                color: color,
                size: 20,
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: done ? AppColors.primary : AppColors.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: active ? FontWeight.bold : FontWeight.normal,
                    color: color,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
