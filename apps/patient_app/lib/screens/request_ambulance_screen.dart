import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/ambulance_provider.dart';
import 'ambulance_tracking_screen.dart';

/// Book an ambulance: emergency vs scheduled, pickup, destination, and a
/// vehicle-type picker that shows a live fare estimate.
class RequestAmbulanceScreen extends StatefulWidget {
  const RequestAmbulanceScreen({super.key});

  @override
  State<RequestAmbulanceScreen> createState() => _RequestAmbulanceScreenState();
}

class _RequestAmbulanceScreenState extends State<RequestAmbulanceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pickupController = TextEditingController();
  final _destinationController = TextEditingController();
  final _contactController = TextEditingController();
  final _complaintController = TextEditingController();

  String _requestType = 'emergency';
  String? _selectedVehicleType;
  DateTime? _scheduledAt;

  // Demo coordinates near the clinic city; a production app would resolve
  // these from device GPS / a place picker.
  static const double _pickupLat = 22.5867;
  static const double _pickupLng = 88.4172;
  static const double _destinationLat = 22.58;
  static const double _destinationLng = 88.41;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AmbulanceProvider>().loadTypes();
    });
  }

  @override
  void dispose() {
    _pickupController.dispose();
    _destinationController.dispose();
    _contactController.dispose();
    _complaintController.dispose();
    super.dispose();
  }

  void _selectVehicleType(String type) {
    setState(() => _selectedVehicleType = type);
    context.read<AmbulanceProvider>().estimateFare(
          vehicleType: type,
          pickupLat: _pickupLat,
          pickupLng: _pickupLng,
          destinationLat: _destinationLat,
          destinationLng: _destinationLng,
        );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVehicleType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose an ambulance type.')),
      );
      return;
    }
    if (_requestType == 'scheduled' && _scheduledAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please pick a scheduled time.')),
      );
      return;
    }

    final provider = context.read<AmbulanceProvider>();
    final request = await provider.book(
      vehicleType: _selectedVehicleType!,
      requestType: _requestType,
      pickupAddress: _pickupController.text.trim(),
      contactPhone: _contactController.text.trim(),
      pickupLat: _pickupLat,
      pickupLng: _pickupLng,
      destinationAddress: _destinationController.text.trim().isEmpty
          ? null
          : _destinationController.text.trim(),
      destinationLat: _destinationLat,
      destinationLng: _destinationLng,
      chiefComplaint: _complaintController.text.trim().isEmpty
          ? null
          : _complaintController.text.trim(),
      scheduledAt: _scheduledAt?.toIso8601String(),
      priority: _requestType == 'emergency' ? 'high' : 'normal',
    );

    if (!mounted) return;
    if (request == null || request.id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(provider.error ?? 'Booking failed.')),
      );
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => AmbulanceTrackingScreen(requestId: request.id!),
      ),
    );
  }

  Future<void> _pickSchedule() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(hours: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (time == null) return;
    setState(() {
      _scheduledAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AmbulanceProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Ambulance'),
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'emergency', label: Text('Emergency'), icon: Icon(Icons.emergency)),
                ButtonSegment(value: 'scheduled', label: Text('Scheduled'), icon: Icon(Icons.schedule)),
              ],
              selected: {_requestType},
              onSelectionChanged: (s) => setState(() => _requestType = s.first),
            ),
            if (_requestType == 'scheduled') ...[
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: _pickSchedule,
                icon: const Icon(Icons.event),
                label: Text(_scheduledAt == null
                    ? 'Pick date & time'
                    : _scheduledAt!.toString().substring(0, 16)),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _pickupController,
              decoration: const InputDecoration(
                labelText: 'Pickup address',
                prefixIcon: Icon(Icons.my_location),
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Pickup address is required' : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _destinationController,
              decoration: const InputDecoration(
                labelText: 'Destination hospital (optional)',
                prefixIcon: Icon(Icons.local_hospital),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _contactController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Contact phone',
                prefixIcon: Icon(Icons.phone),
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Contact phone is required' : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _complaintController,
              decoration: const InputDecoration(
                labelText: 'Chief complaint (optional)',
                prefixIcon: Icon(Icons.notes),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Choose ambulance type',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            if (provider.isLoadingTypes)
              const Center(child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: CircularProgressIndicator(),
              ))
            else if (provider.types.isEmpty)
              const EmptyStateCard(
                icon: Icons.no_transfer,
                title: 'No ambulances available',
                message: 'This clinic has no ambulances registered yet.',
              )
            else
              ...provider.types.map((t) => _VehicleTypeTile(
                    type: t,
                    selected: _selectedVehicleType == t.type,
                    onTap: () => _selectVehicleType(t.type),
                  )),
            const SizedBox(height: AppSpacing.md),
            if (_selectedVehicleType != null)
              _FareEstimateCard(
                isLoading: provider.isEstimating,
                estimate: provider.estimate,
              ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              text: _requestType == 'emergency'
                  ? 'Request Ambulance Now'
                  : 'Schedule Ambulance',
              icon: Icons.emergency,
              isLoading: provider.isBooking,
              backgroundColor: AppColors.error,
              onPressed: provider.isBooking ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleTypeTile extends StatelessWidget {
  const _VehicleTypeTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final AmbulanceVehicleType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: DashboardCard(
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${type.type} · ${type.label}',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    'Base ₹${type.baseFare.toStringAsFixed(0)} + ₹${type.perKmRate.toStringAsFixed(0)}/km',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Text(
              type.isAvailable ? '${type.availableCount} available' : 'None',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: type.isAvailable ? AppColors.success : AppColors.error,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FareEstimateCard extends StatelessWidget {
  const _FareEstimateCard({required this.isLoading, required this.estimate});

  final bool isLoading;
  final AmbulanceFareEstimate? estimate;

  @override
  Widget build(BuildContext context) {
    return DashboardCard(
      child: isLoading
          ? const Center(child: Padding(
              padding: EdgeInsets.all(AppSpacing.sm),
              child: CircularProgressIndicator(),
            ))
          : estimate == null
              ? const Text('Fare estimate unavailable.')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Estimated fare',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      '₹${estimate!.estimatedFare.toStringAsFixed(2)}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      '${estimate!.distanceKm.toStringAsFixed(1)} km · ₹${estimate!.baseFare.toStringAsFixed(0)} base + ₹${estimate!.perKmRate.toStringAsFixed(0)}/km',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
    );
  }
}
