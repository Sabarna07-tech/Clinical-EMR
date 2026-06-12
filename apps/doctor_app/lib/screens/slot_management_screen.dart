import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:clinic_domain/models/doctor_availability.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';
import '../services/settings_service.dart';
import '../services/api_availability_repository.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class SlotManagementScreen extends StatefulWidget {
  const SlotManagementScreen({super.key});

  @override
  State<SlotManagementScreen> createState() => _SlotManagementScreenState();
}

class _SlotManagementScreenState extends State<SlotManagementScreen> {
  bool _isLoading = true;
  DoctorAvailability? _availability;
  String _doctorId = '';

  // Working days
  final List<String> _allDays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];
  List<String> _selectedDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  // Clinic timings
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);

  // Slot config
  final _slotDurationController = TextEditingController(text: '15');
  final _bufferTimeController = TextEditingController(text: '5');
  final _maxPerSlotController = TextEditingController(text: '1');

  // Blocked & leave dates
  List<DateTime> _blockedDates = [];
  List<DateTime> _leaveDates = [];

  @override
  void initState() {
    super.initState();
    _loadAvailability();
  }

  @override
  void dispose() {
    _slotDurationController.dispose();
    _bufferTimeController.dispose();
    _maxPerSlotController.dispose();
    super.dispose();
  }

  Future<void> _loadAvailability() async {
    final doctor = await DatabaseHelper.instance.getActiveDoctor();
    if (doctor == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }
    _doctorId = doctor.id;

    final existing = await DatabaseHelper.instance.getDoctorAvailability(
      doctor.id,
    );
    if (existing != null) {
      _availability = existing;
      // Parse working days
      try {
        final days = List<String>.from(jsonDecode(existing.workingDays));
        _selectedDays = days;
      } catch (_) {}

      // Parse clinic timings
      try {
        final timings =
            jsonDecode(existing.clinicTimings) as Map<String, dynamic>;
        final startParts = (timings['start'] as String).split(':');
        final endParts = (timings['end'] as String).split(':');
        _startTime = TimeOfDay(
          hour: int.parse(startParts[0]),
          minute: int.parse(startParts[1]),
        );
        _endTime = TimeOfDay(
          hour: int.parse(endParts[0]),
          minute: int.parse(endParts[1]),
        );
      } catch (_) {}

      _slotDurationController.text = existing.slotDurationMinutes.toString();
      _bufferTimeController.text = existing.bufferTimeMinutes.toString();
      _maxPerSlotController.text = existing.maxAppointmentsPerSlot.toString();

      // Parse blocked dates
      if (existing.blockedDates != null) {
        try {
          _blockedDates = List<String>.from(
            jsonDecode(existing.blockedDates!),
          ).map((s) => DateTime.parse(s)).toList();
        } catch (_) {}
      }
      if (existing.leaveDates != null) {
        try {
          _leaveDates = List<String>.from(
            jsonDecode(existing.leaveDates!),
          ).map((s) => DateTime.parse(s)).toList();
        } catch (_) {}
      }
    }

    if (mounted) setState(() => _isLoading = false);
  }

  String _formatTimeOfDay(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  String _formatDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Future<void> _save() async {
    final now = DateTime.now().toIso8601String();
    final timingsJson = jsonEncode({
      'start': _formatTimeOfDay(_startTime),
      'end': _formatTimeOfDay(_endTime),
    });

    final availability = DoctorAvailability(
      id: _availability?.id,
      doctorId: _doctorId,
      workingDays: jsonEncode(_selectedDays),
      clinicTimings: timingsJson,
      slotDurationMinutes: int.tryParse(_slotDurationController.text) ?? 15,
      bufferTimeMinutes: int.tryParse(_bufferTimeController.text) ?? 5,
      maxAppointmentsPerSlot: int.tryParse(_maxPerSlotController.text) ?? 1,
      blockedDates: _blockedDates.isNotEmpty
          ? jsonEncode(_blockedDates.map(_formatDate).toList())
          : null,
      leaveDates: _leaveDates.isNotEmpty
          ? jsonEncode(_leaveDates.map(_formatDate).toList())
          : null,
      createdAt: _availability?.createdAt ?? now,
      updatedAt: now,
    );

    if (_availability?.id != null) {
      await DatabaseHelper.instance.updateDoctorAvailability(availability);
    } else {
      await DatabaseHelper.instance.saveDoctorAvailability(availability);
    }

    final isOffline = await SettingsService.isOfflineMode();
    if (!isOffline && _doctorId.isNotEmpty) {
      try {
        final repo = ApiAvailabilityRepository();
        await repo.updateAvailability(_doctorId, {
          'working_days': _selectedDays,
          'clinic_timings': {
            'start': _formatTimeOfDay(_startTime),
            'end': _formatTimeOfDay(_endTime),
          },
          'slot_duration_minutes': availability.slotDurationMinutes,
          'buffer_time_minutes': availability.bufferTimeMinutes,
          'max_appointments_per_slot': availability.maxAppointmentsPerSlot,
          'blocked_dates': _blockedDates.map(_formatDate).toList(),
          'leave_dates': _leaveDates.map(_formatDate).toList(),
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to sync to backend: $e')),
          );
        }
      }
    }

    await AuditService.logAction(
      entityType: 'doctor_availability',
      entityId: _availability?.id ?? '0',
      action: 'update',
      summary:
          'Updated slot configuration. Slot: ${availability.slotDurationMinutes}min, Buffer: ${availability.bufferTimeMinutes}min',
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Availability settings saved')),
      );
      Navigator.pop(context);
    }
  }

  Future<void> _pickDateForList(List<DateTime> dateList, String label) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2101),
    );
    if (picked != null &&
        !dateList.any(
          (d) =>
              d.year == picked.year &&
              d.month == picked.month &&
              d.day == picked.day,
        )) {
      setState(() => dateList.add(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Slot Management')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Slot Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            tooltip: 'Save',
            onPressed: _save,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Working Days
          const SectionHeader(title: 'Working Days'),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            children: _allDays.map((day) {
              final selected = _selectedDays.contains(day);
              return FilterChip(
                label: Text(day),
                selected: selected,
                selectedColor: AppColors.primary.withValues(alpha: 0.2),
                onSelected: (val) {
                  setState(() {
                    if (val) {
                      _selectedDays.add(day);
                    } else {
                      _selectedDays.remove(day);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Clinic Timings
          const SectionHeader(title: 'Clinic Timings'),
          const SizedBox(height: AppSpacing.sm),
          DashboardCard(
            padding: EdgeInsets.zero,
            child: Row(
              children: [
                Expanded(
                  child: ListTile(
                    title: Text('Start: ${_startTime.format(context)}'),
                    trailing: const Icon(
                      Icons.access_time,
                      color: AppColors.primary,
                    ),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _startTime,
                      );
                      if (picked != null) setState(() => _startTime = picked);
                    },
                  ),
                ),
                Expanded(
                  child: ListTile(
                    title: Text('End: ${_endTime.format(context)}'),
                    trailing: const Icon(
                      Icons.access_time,
                      color: AppColors.primary,
                    ),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _endTime,
                      );
                      if (picked != null) setState(() => _endTime = picked);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Slot Configuration
          const SectionHeader(title: 'Slot Configuration'),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _slotDurationController,
                  decoration: const InputDecoration(
                    labelText: 'Duration (min)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _bufferTimeController,
                  decoration: const InputDecoration(
                    labelText: 'Buffer (min)',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _maxPerSlotController,
                  decoration: const InputDecoration(
                    labelText: 'Max/Slot',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Blocked Dates
          SectionHeader(
            title: 'Blocked Dates',
            actionWidget: IconButton(
              icon: const Icon(
                Icons.add_circle_outline,
                color: AppColors.error,
              ),
              onPressed: () => _pickDateForList(_blockedDates, 'Blocked'),
            ),
          ),
          if (_blockedDates.isEmpty)
            const Text('None', style: TextStyle(color: Colors.grey))
          else
            Wrap(
              spacing: 6,
              children: _blockedDates
                  .map(
                    (d) => Chip(
                      label: Text(_formatDate(d)),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () => setState(() => _blockedDates.remove(d)),
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: AppSpacing.md),

          // Leave Dates
          SectionHeader(
            title: 'Leave Dates',
            actionWidget: IconButton(
              icon: const Icon(
                Icons.add_circle_outline,
                color: AppColors.warning,
              ),
              onPressed: () => _pickDateForList(_leaveDates, 'Leave'),
            ),
          ),
          if (_leaveDates.isEmpty)
            const Text('None', style: TextStyle(color: Colors.grey))
          else
            Wrap(
              spacing: 6,
              children: _leaveDates
                  .map(
                    (d) => Chip(
                      label: Text(_formatDate(d)),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () => setState(() => _leaveDates.remove(d)),
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: AppSpacing.xl),

          // Save Button
          PrimaryButton(
            onPressed: _save,
            icon: Icons.save,
            text: 'Save Availability Settings',
            isFullWidth: true,
          ),
        ],
      ),
    );
  }
}
