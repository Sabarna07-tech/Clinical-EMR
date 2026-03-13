import 'package:flutter/material.dart';
import '../models/appointment.dart';
import '../services/database_helper.dart';
import 'add_visit_screen.dart';
import 'appointment_request_inbox_screen.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/common/buttons.dart';
import '../widgets/common/cards.dart';
import '../widgets/common/chips.dart';
import '../widgets/common/inputs.dart';
import '../widgets/common/animated_entrance.dart';

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> with SingleTickerProviderStateMixin {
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
      final dateStr = _formatDate(_selectedDate);
      List<Appointment> results = [];
      
      if (_searchQuery.isNotEmpty) {
        results = await DatabaseHelper.instance.searchAppointmentsByPatientNameOrPhone(_searchQuery, dateStr);
      } else {
        results = await DatabaseHelper.instance.getAppointmentsByDate(dateStr);
      }
      
      // Also automatically mark missed appointments for past days as no_show
      final now = DateTime.now();
      if (_selectedDate.year <= now.year && _selectedDate.month <= now.month && _selectedDate.day < now.day) {
         for(var app in results) {
           if (app.status == 'booked') {
             app.status = 'no_show';
             await DatabaseHelper.instance.updateAppointment(app);
           }
         }
      } else if (_selectedDate.day == now.day) {
        // Mark past times today as no_show if still "booked"
        for(var app in results) {
           if (app.status == 'booked') {
             final timeParts = app.appointmentTime.split(':');
             if (timeParts.length == 2) {
               final hour = int.parse(timeParts[0]);
               final minute = int.parse(timeParts[1]);
               final appTime = DateTime.now().copyWith(hour: hour, minute: minute);
               // Give 1 hour grace period before marking no_show automatically
               if (now.isAfter(appTime.add(const Duration(hours: 1)))) {
                 app.status = 'no_show';
                 await DatabaseHelper.instance.updateAppointment(app);
               }
             }
           }
         }
      }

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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading appointments: $e')));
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

  Future<void> _updateStatus(Appointment appointment, String newStatus) async {
    appointment.status = newStatus;
    await DatabaseHelper.instance.updateAppointment(appointment);
    _loadAppointments();
  }

  Widget _buildStatusChip(String status) {
    switch (status) {
      case 'booked': return StatusChip.info('BOOKED');
      case 'arrived': return StatusChip.warning('ARRIVED');
      case 'in_consultation': return StatusChip(label: 'IN CONSULT', color: AppColors.secondary, backgroundColor: AppColors.secondary.withValues(alpha: 0.1));
      case 'completed': return StatusChip.success('COMPLETED');
      case 'cancelled': return StatusChip.error('CANCELLED');
      case 'no_show': return StatusChip(label: 'NO SHOW', color: AppColors.textTertiary, backgroundColor: AppColors.textTertiary.withValues(alpha: 0.1));
      default: return StatusChip.info('BOOKED');
    }
  }

  Future<void> _startConsultation(Appointment appointment) async {
    // Navigate to Add Visit Screen directly and pass patient ID
    // Transition status to in_consultation
    if (appointment.status == 'booked' || appointment.status == 'arrived') {
      await _updateStatus(appointment, 'in_consultation');
    }
    
    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AddVisitScreen(patientId: appointment.patientId),
        ),
      ).then((_) {
        // When coming back, maybe it's completed now
        // A smarter way would pass a callback, but for simplicity we reload
        // and let doctor manually mark complete or we assume complete.
        _loadAppointments();
      });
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
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                ),
              ],
            ),
            title: FutureBuilder(
              future: DatabaseHelper.instance.getAllPatients(), // For simplicity, we fetch all and find
              builder: (context, AsyncSnapshot<List<dynamic>> snapshot) {
                if (snapshot.hasData) {
                  final patient = snapshot.data!.cast<dynamic>().where(
                    (p) => p.patientId == appointment.patientId,
                  ).firstOrNull;
                  return Text(
                    patient != null ? patient.name : 'Unknown Patient',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  );
                }
                return const Text('Loading...');
              }
            ),
            subtitle: Row(
              children: [
                _buildStatusChip(appointment.status),
              ],
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (appointment.reason != null && appointment.reason!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: Text('Reason: ${appointment.reason}'),
                      ),
                    if (appointment.notes != null && appointment.notes!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16.0),
                        child: Text('Notes: ${appointment.notes}'),
                      ),
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 8.0,
                      alignment: WrapAlignment.center,
                      children: [
                        if (appointment.status == 'booked')
                          PrimaryButton(
                            onPressed: () => _updateStatus(appointment, 'arrived'),
                            text: 'Mark Arrived',
                          ),
                        if (appointment.status == 'booked' || appointment.status == 'arrived')
                          PrimaryButton(
                            onPressed: () => _startConsultation(appointment),
                            text: 'Start Consultation',
                          ),
                        if (appointment.status == 'in_consultation')
                          PrimaryButton(
                            onPressed: () => _updateStatus(appointment, 'completed'),
                            text: 'Mark Completed',
                          ),
                        if (appointment.status != 'cancelled' && appointment.status != 'completed')
                          SecondaryButton(
                            onPressed: () => _updateStatus(appointment, 'cancelled'),
                            text: 'Cancel',
                            foregroundColor: AppColors.error,
                            sideColor: AppColors.errorBg,
                          ),
                      ],
                    )
                  ],
                ),
              )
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
    
    // In queue view, we might only want to see booked, arrived, in_consultation
    final activeQueue = _appointments.where((a) => 
      a.status == 'booked' || a.status == 'arrived' || a.status == 'in_consultation'
    ).toList();
    
    // Sort so arrived sits on top, then booked, then in_con
    activeQueue.sort((a, b) {
      const order = {'in_consultation': 0, 'arrived': 1, 'booked': 2};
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
              GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AppointmentRequestInboxScreen()),
                  ).then((_) => _loadAppointments());
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  color: AppColors.warning,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inbox, color: AppColors.textPrimary, size: 18),
                      SizedBox(width: AppSpacing.xs),
                      Text('View Appointment Requests', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right, color: AppColors.textPrimary, size: 18),
                    ],
                  ),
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
                  Expanded(
                    child: _buildAppointmentList(activeQueue),
                  ),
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
                            const Icon(Icons.calendar_today, color: AppColors.primary),
                            const SizedBox(width: AppSpacing.sm),
                            Text(
                              _formatDate(_selectedDate),
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                  Expanded(
                    child: _buildAppointmentList(_appointments),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ));
  }
}
