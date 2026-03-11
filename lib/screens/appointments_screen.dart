import 'package:flutter/material.dart';
import '../models/appointment.dart';
import '../services/database_helper.dart';
import 'add_visit_screen.dart';
import 'appointment_request_inbox_screen.dart';

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({Key? key}) : super(key: key);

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
              primary: Colors.teal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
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
    Color color;
    switch (status) {
      case 'booked':
        color = Colors.blue;
        break;
      case 'arrived':
        color = Colors.orange;
        break;
      case 'in_consultation':
        color = Colors.purple;
        break;
      case 'completed':
        color = Colors.green;
        break;
      case 'cancelled':
        color = Colors.red;
        break;
      case 'no_show':
        color = Colors.grey;
        break;
      default:
        color = Colors.blue;
    }
    return Chip(
      label: Text(
        status.toUpperCase().replaceAll('_', ' '),
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      backgroundColor: color,
      padding: const EdgeInsets.all(0),
    );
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
      return const Center(
        child: Text('No appointments found.', style: TextStyle(fontSize: 16)),
      );
    }

    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (context, index) {
        final appointment = list[index];
        return Card(
          elevation: 2,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ExpansionTile(
            leading: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.access_time, color: Colors.teal),
                const SizedBox(height: 4),
                Text(
                  appointment.appointmentTime,
                  style: const TextStyle(fontWeight: FontWeight.bold),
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
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                            onPressed: () => _updateStatus(appointment, 'arrived'),
                            child: const Text('Mark Arrived'),
                          ),
                        if (appointment.status == 'booked' || appointment.status == 'arrived')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.purple),
                            onPressed: () => _startConsultation(appointment),
                            child: const Text('Start Consultation'),
                          ),
                        if (appointment.status == 'in_consultation')
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                            onPressed: () => _updateStatus(appointment, 'completed'),
                            child: const Text('Mark Completed'),
                          ),
                        if (appointment.status != 'cancelled' && appointment.status != 'completed')
                          OutlinedButton(
                            onPressed: () => _updateStatus(appointment, 'cancelled'),
                            child: const Text('Cancel', style: TextStyle(color: Colors.red)),
                          ),
                      ],
                    )
                  ],
                ),
              )
            ],
          ),
        );
      },
    );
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
          color: Colors.teal,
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: Colors.orange.shade600,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.inbox, color: Colors.white, size: 18),
                      SizedBox(width: 8),
                      Text('View Appointment Requests', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 13)),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right, color: Colors.white, size: 18),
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
                    padding: const EdgeInsets.all(16.0),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search by patient name...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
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
                  Card(
                    margin: const EdgeInsets.all(16),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.calendar_today, color: Colors.teal),
                              const SizedBox(width: 8),
                              Text(
                                _formatDate(_selectedDate),
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          ElevatedButton(
                            onPressed: () => _selectDate(context),
                            child: const Text('Change Date'),
                          ),
                        ],
                      ),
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
