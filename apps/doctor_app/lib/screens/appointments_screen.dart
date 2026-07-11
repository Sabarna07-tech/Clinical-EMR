import 'package:flutter/material.dart';
import 'package:clinic_domain/models/appointment.dart';
import 'package:provider/provider.dart';
import '../providers/appointment_provider.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/inputs.dart';
import 'package:clinic_ui_widgets/widgets/common/animated_entrance.dart';
import '../services/api_telehealth_service.dart';
import '../widgets/queue_call_next_card.dart';
import 'telehealth_screen.dart';

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  DateTime _selectedDate = DateTime.now();
  List<Appointment> _appointments = [];
  bool _isLoading = false;

  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAppointments();
    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {
          _searchQuery = '';
          _searchController.clear();
        });
        _loadAppointments();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) {
    return "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  Future<void> _loadAppointments() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final provider = context.read<AppointmentProvider>();
      await provider.loadAppointments();

      final dateStr = _formatDate(_selectedDate);
      final all = provider.appointments;
      final filteredByDate = all
          .where((item) => item.appointmentDate == dateStr)
          .toList();
      final query = _searchQuery.trim().toLowerCase();

      final results = query.isEmpty
          ? filteredByDate
          : filteredByDate.where((item) {
              final reason = (item.reason ?? '').toLowerCase();
              final notes = (item.notes ?? '').toLowerCase();
              final patientTag = 'patient ${item.patientId}'.toLowerCase();
              return reason.contains(query) ||
                  notes.contains(query) ||
                  patientTag.contains(query);
            }).toList();

      if (mounted) {
        setState(() {
          _appointments = results;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading appointments: $e')),
        );
      }
    }
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
      _loadAppointments();
    }
  }

  Future<void> _startTeleconsult(Appointment appointment) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final telehealthService = ApiTelehealthService();

    final session = await telehealthService.createSession(
      patientId: appointment.patientId,
      appointmentId: appointment.id,
    );
    if (session == null || session['id'] == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not start teleconsult session.')),
      );
      return;
    }

    final sessionId = session['id'].toString();
    await telehealthService.startSession(sessionId);
    if (!mounted) return;
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => TelehealthScreen(sessionId: sessionId, isCaller: true),
      ),
    );
  }

  Future<void> _updateStatus(Appointment appointment, String newStatus) async {
    final provider = context.read<AppointmentProvider>();
    final id = appointment.id;
    if (id == null) return;

    final ok = newStatus == 'approved'
        ? await provider.approveAppointment(id)
        : await provider.rejectAppointment(id);

    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to update appointment request status.'),
        ),
      );
    }

    await _loadAppointments();
  }

  Widget _buildStatusChip(String status) {
    switch (status) {
      case 'booked':
        return StatusChip.info('BOOKED');
      case 'pending':
        return StatusChip.warning('PENDING');
      case 'approved':
        return StatusChip.success('APPROVED');
      case 'rejected':
        return StatusChip.error('REJECTED');
      case 'arrived':
        return StatusChip.warning('ARRIVED');
      case 'in_consultation':
        return StatusChip(
          label: 'IN CONSULT',
          color: AppColors.secondary,
          backgroundColor: AppColors.secondary.withValues(alpha: 0.1),
        );
      case 'completed':
        return StatusChip.success('COMPLETED');
      case 'cancelled':
        return StatusChip.error('CANCELLED');
      case 'no_show':
        return StatusChip(
          label: 'NO SHOW',
          color: AppColors.textTertiary,
          backgroundColor: AppColors.textTertiary.withValues(alpha: 0.1),
        );
      default:
        return StatusChip.info('BOOKED');
    }
  }

  Widget _buildAppointmentList(List<Appointment> list) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (list.isEmpty) {
      return const EmptyStateCard(
        icon: Icons.event_busy,
        title: 'No Appointments',
        message: 'There are no active appointments for this view.',
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAppointments,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: list.length,
        itemBuilder: (context, index) {
          final appointment = list[index];
          return AnimatedEntrance(
            delay: Duration(milliseconds: 50 * index.clamp(0, 10)),
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: DashboardCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  leading: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.access_time, color: AppColors.primary),
                      const SizedBox(height: 4),
                      Text(
                        appointment.appointmentTime,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  title: Text(
                    'Patient ${appointment.patientId}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  subtitle: Row(
                    children: [_buildStatusChip(appointment.status)],
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (appointment.reason != null &&
                              appointment.reason!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: Text('Reason: ${appointment.reason}'),
                            ),
                          if (appointment.notes != null &&
                              appointment.notes!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16.0),
                              child: Text('Notes: ${appointment.notes}'),
                            ),
                          Wrap(
                            spacing: 8.0,
                            runSpacing: 8.0,
                            alignment: WrapAlignment.center,
                            children: [
                              if (appointment.status == 'pending')
                                PrimaryButton(
                                  onPressed: () =>
                                      _updateStatus(appointment, 'approved'),
                                  text: 'Approve',
                                ),
                              if (appointment.status == 'pending')
                                SecondaryButton(
                                  onPressed: () =>
                                      _updateStatus(appointment, 'rejected'),
                                  text: 'Reject',
                                  foregroundColor: AppColors.error,
                                  sideColor: AppColors.errorBg,
                                ),
                              if (appointment.status == 'booked' ||
                                  appointment.status == 'approved' ||
                                  appointment.status == 'arrived')
                                SecondaryButton(
                                  onPressed: () =>
                                      _startTeleconsult(appointment),
                                  text: 'Start Teleconsult',
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ], // ExpansionTile children
                ), // ExpansionTile
              ), // DashboardCard
            ), // Padding
          ); // AnimatedEntrance
        }, // itemBuilder
      ), // ListView.builder
    ); // RefreshIndicator
  }

  @override
  Widget build(BuildContext context) {
    // Split appointments for Queue view
    final todayStr = _formatDate(DateTime.now());
    final isToday = _formatDate(_selectedDate) == todayStr;

    // In queue view, include pending requests plus active consultation flow statuses
    final activeQueue = _appointments
        .where(
          (a) =>
              a.status == 'pending' ||
              a.status == 'booked' ||
              a.status == 'arrived' ||
              a.status == 'in_consultation',
        )
        .toList();

    // Sort so pending requests appear first, then in-consultation and queued items.
    activeQueue.sort((a, b) {
      const order = {
        'pending': 0,
        'in_consultation': 1,
        'arrived': 2,
        'booked': 3,
      };
      final aOrd = order[a.status] ?? 3;
      final bOrd = order[b.status] ?? 3;
      return aOrd.compareTo(bOrd);
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Appointments')),
      body: Column(
        children: [
          Material(
            color: AppColors.primary,
            child: Column(
              children: [
                TabBar(
                  controller: _tabController,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: Colors.white,
                  tabs: const [
                    Tab(text: "Today's Queue", icon: Icon(Icons.people)),
                    Tab(text: 'Calendar', icon: Icon(Icons.calendar_month)),
                  ],
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  color: AppColors.warning,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.cloud_done,
                        color: AppColors.textPrimary,
                        size: 18,
                      ),
                      SizedBox(width: AppSpacing.xs),
                      Text(
                        'Live backend appointments connected',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Today's Queue
                Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md, AppSpacing.md, AppSpacing.md, 0,
                      ),
                      child: QueueCallNextCard(),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: SearchBarInput(
                        controller: _searchController,
                        hintText: 'Search by patient name...',
                        onChanged: (val) {
                          _searchQuery = val;
                          if (isToday) {
                            _selectedDate = DateTime.now();
                          }
                          _loadAppointments();
                        },
                      ),
                    ),
                    if (!isToday && _searchQuery.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(8),
                        color: Colors.orange.shade100,
                        width: double.infinity,
                        child: const Text(
                          "You are viewing a past/future date. Showing active queue for that date.",
                          textAlign: TextAlign.center,
                        ),
                      ),
                    Expanded(child: _buildAppointmentList(activeQueue)),
                  ],
                ),

                // Tab 2: Calendar View
                Column(
                  children: [
                    DashboardCard(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.calendar_today,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Text(
                                _formatDate(_selectedDate),
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          GhostButton(
                            onPressed: () => _selectDate(context),
                            text: 'Change Date',
                          ),
                        ],
                      ),
                    ),
                    Expanded(child: _buildAppointmentList(_appointments)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
