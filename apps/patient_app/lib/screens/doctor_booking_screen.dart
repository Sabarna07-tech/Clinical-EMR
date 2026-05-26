import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';
import 'booking_success_screen.dart';

class DoctorBookingScreen extends StatefulWidget {
  const DoctorBookingScreen({
    super.key,
    required this.doctor,
    required this.clinicId,
    required this.doctorId,
  });

  final Doctor doctor;
  final String clinicId;
  final String doctorId;

  @override
  State<DoctorBookingScreen> createState() => _DoctorBookingScreenState();
}

class _DoctorBookingScreenState extends State<DoctorBookingScreen> {
  final TextEditingController _reasonController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  List<String> _slots = [];
  String? _selectedSlot;
  bool _isLoadingSlots = false;

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    setState(() {
      _isLoadingSlots = true;
      _selectedSlot = null;
    });

    final provider = context.read<PatientDashboardProvider>();
    final available = await provider.getAvailableSlots(
      widget.doctorId,
      _selectedDate,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _slots = available;
      _isLoadingSlots = false;
    });
  }

  List<DateTime> _nextSevenDays() {
    final today = DateTime.now();
    return List<DateTime>.generate(
      7,
      (index) => DateTime(today.year, today.month, today.day + index),
    );
  }

  String _formatDateLabel(DateTime date) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final weekday = weekdays[date.weekday - 1];
    final month = months[date.month - 1];
    return '$weekday, ${date.day} $month';
  }

  Future<void> _confirmBooking() async {
    final selectedSlot = _selectedSlot;
    if (selectedSlot == null) {
      return;
    }

    final provider = context.read<PatientDashboardProvider>();
    if (widget.clinicId.trim().isEmpty || widget.doctorId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Doctor details are incomplete.')),
      );
      return;
    }

    final success = await provider.submitBooking(
      doctor: widget.doctor,
      date: _selectedDate,
      slot: selectedSlot,
      reasonForVisit: _reasonController.text,
      clinicId: widget.clinicId,
      doctorId: widget.doctorId,
    );

    if (!mounted) {
      return;
    }

    if (success) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => BookingSuccessScreen(
            doctorName: widget.doctor.displayName,
            dateLabel: _formatDateLabel(_selectedDate),
            slot: selectedSlot,
          ),
        ),
      );
      return;
    }

    final error = provider.bookingError ?? 'Unable to confirm booking.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();
    final isSubmitEnabled = _selectedSlot != null && !provider.isBooking;

    return Scaffold(
      appBar: AppBar(title: const Text('Book Appointment')),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.md),
        child: FilledButton(
          onPressed: isSubmitEnabled ? _confirmBooking : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 52),
          ),
          child: provider.isBooking
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Confirm Booking'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          DashboardCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.doctor.displayName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(widget.doctor.specializationLabel),
                const SizedBox(height: AppSpacing.xs),
                Text('Clinic Address: Pulse Care Clinic, Salt Lake, Kolkata'),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'Consultation Fee: ₹${(widget.doctor.yearsOfExperience ?? 8) * 100}',
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('Select Date', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 46,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _nextSevenDays().length,
              itemBuilder: (context, index) {
                final date = _nextSevenDays()[index];
                final isSelected =
                    date.year == _selectedDate.year &&
                    date.month == _selectedDate.month &&
                    date.day == _selectedDate.day;

                return Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xs),
                  child: ChoiceChip(
                    label: Text(_formatDateLabel(date)),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() => _selectedDate = date);
                      _loadSlots();
                    },
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Available Slots',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_isLoadingSlots)
            const Center(child: CircularProgressIndicator())
          else if (_slots.isEmpty)
            const EmptyStateCard(
              icon: Icons.schedule,
              title: 'No slots available',
              message: 'Please try another day.',
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _slots.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisSpacing: AppSpacing.sm,
                mainAxisExtent: 48,
              ),
              itemBuilder: (context, index) {
                final slot = _slots[index];
                final isSelected = slot == _selectedSlot;
                return OutlinedButton(
                  onPressed: () => setState(() => _selectedSlot = slot),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: isSelected
                          ? AppColors.primary
                          : Theme.of(context).dividerColor,
                    ),
                    backgroundColor: isSelected
                        ? AppColors.primary.withValues(alpha: 0.08)
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.mdBorder,
                    ),
                  ),
                  child: Text(slot),
                );
              },
            ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Reason for Visit',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            controller: _reasonController,
            minLines: 3,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'Describe your symptoms or consultation reason',
              border: OutlineInputBorder(borderRadius: AppRadius.mdBorder),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}
