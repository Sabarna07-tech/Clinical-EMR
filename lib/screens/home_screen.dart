import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/clinic_provider.dart';
import '../services/database_helper.dart';
import 'add_patient_screen.dart';
import 'patient_details_screen.dart';
import 'backup_settings_screen.dart';
import 'clinic_settings_screen.dart';
import 'appointments_screen.dart';
import 'billing_history_screen.dart';
import 'recycle_bin_screen.dart';
import 'analytics_screen.dart';
import 'about_screen.dart';
import 'appointment_request_inbox_screen.dart';
import 'record_intake_center_screen.dart';
import 'follow_up_due_screen.dart';
import 'workflow_hub_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedIndex = 0;
  String _doctorTitle = 'Clinic Dashboard';

  // Dashboard counts
  int _todayAppointments = 0;
  int _pendingRequests = 0;
  int _pendingRecords = 0;
  int _unreviewedVitals = 0;
  int _todaysComms = 0;

  @override
  void initState() {
    super.initState();
    _loadDoctorInfo();
    _loadDashboardCounts();
  }

  Future<void> _loadDashboardCounts() async {
    final req = await DatabaseHelper.instance.getPendingRequestCount();
    final rec = await DatabaseHelper.instance.getPendingInboundRecordCount();
    final vit = await DatabaseHelper.instance.getUnreviewedVitalsCount();
    final glc = await DatabaseHelper.instance.getUnreviewedGlucoseCount();
    final com = await DatabaseHelper.instance.getTodaysCommunicationCount();
    // Appointments count for today
    final today = DateTime.now().toIso8601String().split('T').first;
    final db = await DatabaseHelper.instance.database;
    final apptRes = await db.rawQuery(
      "SELECT COUNT(*) FROM appointments WHERE appointment_date = ? AND is_deleted = 0", [today],
    );
    final apptCount = apptRes.isNotEmpty ? (apptRes.first.values.first as int? ?? 0) : 0;

    if (mounted) setState(() {
      _todayAppointments = apptCount;
      _pendingRequests = req;
      _pendingRecords = rec;
      _unreviewedVitals = vit + glc;
      _todaysComms = com;
    });
  }

  Future<void> _loadDoctorInfo() async {
    final doctor = await DatabaseHelper.instance.getActiveDoctor();
    if (doctor != null && mounted) {
      setState(() {
        _doctorTitle = 'Dr. ${doctor.fullName} \n${doctor.specializationLabel}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_doctorTitle, style: const TextStyle(fontSize: 16), textAlign: TextAlign.center),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (val) {
              Widget screen;
              switch (val) {
                case 'settings': screen = const ClinicSettingsScreen(); break;
                case 'backup': screen = const BackupSettingsScreen(); break;
                case 'recycle': screen = const RecycleBinScreen(); break;
                case 'about': screen = const AboutScreen(); break;
                default: return;
              }
              Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'settings', child: ListTile(dense: true, leading: Icon(Icons.manage_accounts), title: Text('Clinic Settings'))),
              PopupMenuItem(value: 'backup', child: ListTile(dense: true, leading: Icon(Icons.settings_backup_restore), title: Text('Backup & Restore'))),
              PopupMenuItem(value: 'recycle', child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text('Recycle Bin'))),
              PopupMenuItem(value: 'about', child: ListTile(dense: true, leading: Icon(Icons.info_outline), title: Text('About'))),
            ],
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildDashboard(),
          _buildPatientsTab(),
          const WorkflowHubScreen(),
          const BillingHistoryScreen(),
          const AnalyticsScreen(),
        ],
      ),
      floatingActionButton: _selectedIndex == 1
        ? FloatingActionButton(
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AddPatientScreen()));
            },
            child: const Icon(Icons.person_add),
          )
        : null,
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.teal,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          setState(() => _selectedIndex = index);
          if (index == 0) _loadDashboardCounts();
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Patients'),
          BottomNavigationBarItem(icon: Icon(Icons.work), label: 'Workflow'),
          BottomNavigationBarItem(icon: Icon(Icons.receipt_long), label: 'Billing'),
          BottomNavigationBarItem(icon: Icon(Icons.insights), label: 'Insights'),
        ],
      ),
    );
  }

  // ── Dashboard Tab ──
  Widget _buildDashboard() {
    return RefreshIndicator(
      onRefresh: _loadDashboardCounts,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Quick Actions
            Row(children: [
              Expanded(child: _quickAction(Icons.person_add, 'Add Patient', Colors.teal, () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AddPatientScreen()));
              })),
              const SizedBox(width: 12),
              Expanded(child: _quickAction(Icons.calendar_month, 'Appointments', Colors.blue, () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AppointmentsScreen()));
              })),
            ]),
            const SizedBox(height: 20),
            const Text('Overview', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),

            // Dashboard Grid
            GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.5,
              children: [
                _dashCard('Today\'s Appointments', '$_todayAppointments', Icons.calendar_today, Colors.blue,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppointmentsScreen()))),
                _dashCard('Pending Requests', '$_pendingRequests', Icons.inbox, Colors.orange,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppointmentRequestInboxScreen())).then((_) => _loadDashboardCounts())),
                _dashCard('Uploaded Records', '$_pendingRecords', Icons.cloud_download, Colors.purple,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecordIntakeCenterScreen())).then((_) => _loadDashboardCounts())),
                _dashCard('Follow-Ups Due', '—', Icons.replay, Colors.red,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FollowUpDueScreen()))),
                _dashCard('Monitoring Alerts', '$_unreviewedVitals', Icons.monitor_heart, Colors.teal),
                _dashCard('Reminders Today', '$_todaysComms', Icons.message, Colors.indigo),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dashCard(String title, String count, IconData icon, Color color, {VoidCallback? onTap}) {
    final isZero = count == '0' || count == '—';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: isZero ? Colors.grey.shade50 : color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isZero ? Colors.grey.shade200 : color.withOpacity(0.3)),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Icon(icon, color: isZero ? Colors.grey : color, size: 22),
              Text(count, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isZero ? Colors.grey : color)),
            ]),
            Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isZero ? Colors.grey : Colors.grey.shade800)),
          ],
        ),
      ),
    );
  }

  Widget _quickAction(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }

  // ── Patients Tab ──
  Widget _buildPatientsTab() {
    return Column(
      children: [
        _buildSearchBar(),
        Expanded(
          child: Consumer<ClinicProvider>(
            builder: (context, provider, child) {
              if (provider.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }
              if (provider.searchResults.isEmpty) {
                return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.people_outline, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  const Text('No patients found.', style: TextStyle(fontSize: 16, color: Colors.grey)),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddPatientScreen())),
                    icon: const Icon(Icons.person_add),
                    label: const Text('Register a Patient'),
                  ),
                ]));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: provider.searchResults.length,
                itemBuilder: (context, index) {
                  final patient = provider.searchResults[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Colors.teal.shade100,
                        foregroundColor: Colors.teal.shade900,
                        child: Text(patient.name[0].toUpperCase()),
                      ),
                      title: Text(patient.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${patient.age} yrs • ${patient.sex} | ${patient.phone}'),
                      trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => PatientDetailsScreen(patient: patient),
                        )).then((_) => provider.loadPatients());
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.teal,
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Search by name or phone...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            icon: const Icon(Icons.clear),
            onPressed: () {
              _searchController.clear();
              context.read<ClinicProvider>().searchPatients('');
            },
          ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(30),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        ),
        onChanged: (value) {
          context.read<ClinicProvider>().searchPatients(value);
        },
      ),
    );
  }
}
