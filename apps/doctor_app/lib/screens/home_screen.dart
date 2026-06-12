import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../providers/appointment_provider.dart';
import '../services/clinic_provider.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'add_patient_screen.dart';
import 'patient_details_screen.dart';
import 'backup_settings_screen.dart';
import 'clinic_settings_screen.dart';
import '../services/settings_service.dart';
import 'appointments_screen.dart';
import 'billing_history_screen.dart';
import 'recycle_bin_screen.dart';
import 'analytics_screen.dart';
import 'about_screen.dart';
import 'record_intake_center_screen.dart';
import 'follow_up_due_screen.dart';
import 'workflow_hub_screen.dart';
import 'monitoring_alerts_screen.dart';
import 'pilot_feedback_screen.dart';
import 'staff_management_screen.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/inputs.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'package:clinic_ui_widgets/widgets/common/shimmer_loading.dart';
import 'package:clinic_ui_widgets/widgets/common/animated_entrance.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  late PageController _pageController;
  Timer? _searchDebounce;
  int _selectedIndex = 0;
  String _doctorName = '';
  String _clinicName = '';
  String _specialization = '';

  // Dashboard counts
  int _todayAppointments = 0;
  int _pendingRequests = 0;
  int _pendingRecords = 0;
  int _unreviewedVitals = 0;
  int _todaysComms = 0;
  bool _dashboardLoading = true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _loadDoctorInfo();
    _loadDashboardCounts();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _searchController.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _navigateToTab(int index) {
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
    );
    setState(() => _selectedIndex = index);
    if (index == 0) _loadDashboardCounts();
  }

  Future<void> _loadDashboardCounts() async {
    if (mounted) setState(() => _dashboardLoading = true);
    final appointmentProvider = context.read<AppointmentProvider>();
    await appointmentProvider.refreshDashboardCounts();
    final req = await DatabaseHelper.instance.getPendingRequestCount();
    final rec = await DatabaseHelper.instance.getPendingInboundRecordCount();
    final vit = await DatabaseHelper.instance.getUnreviewedVitalsCount();
    final glc = await DatabaseHelper.instance.getUnreviewedGlucoseCount();
    final com = await DatabaseHelper.instance.getTodaysCommunicationCount();
    final apptCount = appointmentProvider.todayAppointmentCount;
    final pendingFromApi = appointmentProvider.pendingRequestCount;

    if (mounted) {
      setState(() {
        _dashboardLoading = false;
        _todayAppointments = apptCount;
        _pendingRequests = pendingFromApi > 0 ? pendingFromApi : req;
        _pendingRecords = rec;
        _unreviewedVitals = vit + glc;
        _todaysComms = com;
      });
    }
  }

  Future<void> _loadDoctorInfo() async {
    final doctor = await DatabaseHelper.instance.getActiveDoctor();
    final profile = await SettingsService.getClinicProfile();
    if (mounted) {
      setState(() {
        if (doctor != null) {
          _doctorName = 'Dr. ${doctor.fullName}';
          _specialization = doctor.specializationLabel;
        }
        _clinicName = profile['clinic_name']!.isNotEmpty
            ? profile['clinic_name']!
            : 'PulseDesk Clinic';
      });
    }
  }

  String get _appBarTitle {
    switch (_selectedIndex) {
      case 0:
        return 'Dashboard';
      case 1:
        return 'Patients';
      case 2:
        return 'Appointments';
      case 3:
        return 'Billing';
      case 4:
        return 'Insights';
      default:
        return 'PulseDesk';
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final currentUser = auth.currentUser;
    final isDoctor = currentUser?.role == 'Doctor';
    final permissions = currentUser?.permissions;
    final canAddPatient = isDoctor || (permissions?.canAddPatient ?? false);
    final canManageAppointments =
        isDoctor || (permissions?.canManageAppointments ?? false);
    final canManageBilling =
        isDoctor || (permissions?.canManageBilling ?? false);
    final canManageBranchAdmin =
        isDoctor || (permissions?.canManageBranchAdmin ?? false);
    final canAccessStaffManagement = isDoctor || canManageBranchAdmin;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _appBarTitle,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
        scrolledUnderElevation: 0,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (val) {
              Widget screen;
              switch (val) {
                case 'settings':
                  screen = const ClinicSettingsScreen();
                  break;
                case 'staff':
                  screen = const StaffManagementScreen();
                  break;
                case 'backup':
                  screen = const BackupSettingsScreen();
                  break;
                case 'recycle':
                  screen = const RecycleBinScreen();
                  break;
                case 'about':
                  screen = const AboutScreen();
                  break;
                case 'feedback':
                  screen = const PilotFeedbackScreen();
                  break;
                default:
                  return;
              }
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => screen),
              );
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.manage_accounts),
                  title: Text('Clinic Settings'),
                ),
              ),
              if (canAccessStaffManagement)
                const PopupMenuItem(
                  value: 'staff',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.admin_panel_settings_outlined),
                    title: Text('Staff Management'),
                  ),
                ),
              const PopupMenuItem(
                value: 'backup',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.settings_backup_restore),
                  title: Text('Backup & Restore'),
                ),
              ),
              const PopupMenuItem(
                value: 'recycle',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.delete_outline),
                  title: Text('Recycle Bin'),
                ),
              ),
              const PopupMenuItem(
                value: 'about',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.info_outline),
                  title: Text('About'),
                ),
              ),
              const PopupMenuItem(
                value: 'feedback',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.volunteer_activism),
                  title: Text('Pilot Feedback'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: PageView(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() => _selectedIndex = index);
          if (index == 0) _loadDashboardCounts();
        },
        children: [
          _buildDashboard(),
          _buildPatientsTab(),
          const _KeepAliveTab(child: WorkflowHubScreen()),
          const _KeepAliveTab(child: BillingHistoryScreen()),
          const _KeepAliveTab(child: AnalyticsScreen()),
        ],
      ),
      floatingActionButton: _selectedIndex == 1 && canAddPatient
          ? FloatingActionButton(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.surface,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddPatientScreen()),
                );
              },
              child: const Icon(Icons.person_add),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          if (index == 2 && !canManageAppointments) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Appointments access is restricted for this role.',
                ),
              ),
            );
            return;
          }
          if (index == 3 && !canManageBilling) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Billing access is restricted for this role.'),
              ),
            );
            return;
          }
          _navigateToTab(index);
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Patients',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.work_outline,
              color: canManageAppointments ? null : AppColors.textTertiary,
            ),
            selectedIcon: const Icon(Icons.work),
            label: 'Workflow',
          ),
          NavigationDestination(
            icon: Icon(
              Icons.receipt_long_outlined,
              color: canManageBilling ? null : AppColors.textTertiary,
            ),
            selectedIcon: const Icon(Icons.receipt_long),
            label: 'Billing',
          ),
          const NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights),
            label: 'Insights',
          ),
        ],
      ),
    );
  }

  // ── Dashboard Tab ──
  Widget _buildDashboard() {
    final currentUser = context.watch<AuthProvider>().currentUser;
    final isDoctor = currentUser?.role == 'Doctor';
    final permissions = currentUser?.permissions;
    final canAddPatient = isDoctor || (permissions?.canAddPatient ?? false);
    final canManageAppointments =
        isDoctor || (permissions?.canManageAppointments ?? false);

    return RefreshIndicator(
      onRefresh: _loadDashboardCounts,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedEntrance(child: _buildDashboardHeader()),
            const SizedBox(height: AppSpacing.xl),

            // Action Required Section
            if (_pendingRequests > 0 ||
                _pendingRecords > 0 ||
                _unreviewedVitals > 0) ...[
              const AnimatedEntrance(
                delay: Duration(milliseconds: 100),
                child: SectionHeader(title: 'Action Required'),
              ),
              AnimatedEntrance(
                delay: const Duration(milliseconds: 150),
                child: _actionCard(
                  'Appointment Requests',
                  '$_pendingRequests pending',
                  Icons.inbox,
                  AppColors.warning,
                  () => _openScreen(const AppointmentsScreen()),
                ),
              ),
              AnimatedEntrance(
                delay: const Duration(milliseconds: 200),
                child: _actionCard(
                  'Record Intake',
                  '$_pendingRecords to review',
                  Icons.cloud_download,
                  AppColors.secondary,
                  () => _openScreen(const RecordIntakeCenterScreen()),
                ),
              ),
              AnimatedEntrance(
                delay: const Duration(milliseconds: 250),
                child: _actionCard(
                  'Monitoring Alerts',
                  '$_unreviewedVitals unreviewed',
                  Icons.monitor_heart,
                  AppColors.error,
                  () => _openScreen(const MonitoringAlertsScreen()),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],

            // Today's Summary
            const AnimatedEntrance(
              delay: Duration(milliseconds: 100),
              child: SectionHeader(title: 'Today\'s Summary'),
            ),
            AnimatedEntrance(
              delay: const Duration(milliseconds: 150),
              child: _dashboardLoading
                  ? Row(
                      children: [
                        const Expanded(child: ShimmerLoading(height: 76)),
                        const SizedBox(width: AppSpacing.sm),
                        const Expanded(child: ShimmerLoading(height: 76)),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: _metricCard(
                            'Appointments',
                            '$_todayAppointments',
                            Icons.calendar_today,
                            AppColors.primary,
                            onTap: () =>
                                _openScreen(const AppointmentsScreen()),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _metricCard(
                            'Reminders',
                            '$_todaysComms',
                            Icons.message,
                            AppColors.info,
                            onTap: () => _openScreen(const FollowUpDueScreen()),
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AnimatedEntrance(
              delay: const Duration(milliseconds: 200),
              child: _actionCard(
                'Follow-Ups Due',
                'Check patients',
                Icons.replay,
                AppColors.error,
                () => _openScreen(const FollowUpDueScreen()),
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // Quick Actions
            const AnimatedEntrance(
              delay: Duration(milliseconds: 250),
              child: SectionHeader(title: 'Quick Actions'),
            ),
            AnimatedEntrance(
              delay: const Duration(milliseconds: 300),
              child: Row(
                children: [
                  Expanded(
                    child: _quickActionCard(
                      Icons.person_add,
                      'Add Patient',
                      AppColors.primary,
                      canAddPatient
                          ? () => _openScreen(const AddPatientScreen())
                          : () => ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Add patient permission is disabled for this role.',
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _quickActionCard(
                      Icons.calendar_month,
                      'Appointments',
                      AppColors.secondary,
                      canManageAppointments
                          ? () => _openScreen(const AppointmentsScreen())
                          : () => ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Appointments permission is disabled for this role.',
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xxl),
          ],
        ),
      ),
    );
  }

  void _openScreen(Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    ).then((_) => _loadDashboardCounts());
  }

  Widget _buildDashboardHeader() {
    final hour = DateTime.now().hour;
    final String greeting;
    if (hour >= 5 && hour < 12) {
      greeting = 'Good Morning';
    } else if (hour >= 12 && hour < 17) {
      greeting = 'Good Afternoon';
    } else if (hour >= 17 && hour < 21) {
      greeting = 'Good Evening';
    } else {
      greeting = 'Good Night';
    }

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$greeting, $_doctorName',
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Icon(
              Icons.business,
              size: 16,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '$_clinicName • $_specialization',
                style: theme.textTheme.bodyMedium,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionCard(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DashboardCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.1),
            foregroundColor: color,
            child: Icon(icon),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(color: color, fontWeight: FontWeight.w500),
          ),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppColors.textTertiary,
          ),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _metricCard(
    String title,
    String value,
    IconData icon,
    Color color, {
    VoidCallback? onTap,
  }) {
    return MetricCard(
      title: title,
      value: value,
      icon: icon,
      iconColor: color,
      iconBackgroundColor: color.withValues(alpha: 0.1),
      onTap: onTap,
    );
  }

  Widget _quickActionCard(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return _ScaleTapWrapper(
      onTap: onTap,
      child: DashboardCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        color: color.withValues(alpha: 0.05),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: AppSpacing.sm),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ],
        ),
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
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: 5,
                  itemBuilder: (context, index) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ShimmerLoading(height: 72),
                  ),
                );
              }
              if (provider.searchResults.isEmpty) {
                return EmptyStateCard(
                  icon: Icons.people_outline,
                  title: 'No patients found',
                  message:
                      'Try a different search term or register a new patient.',
                  actionText: 'Register a Patient',
                  onActionPressed: () {
                    final permissions = context
                        .read<AuthProvider>()
                        .currentUser
                        ?.permissions;
                    if (permissions?.canAddPatient ?? false) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AddPatientScreen(),
                        ),
                      );
                      return;
                    }
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Add patient permission is disabled for this role.',
                        ),
                      ),
                    );
                  },
                );
              }
              return RefreshIndicator(
                onRefresh: () async => provider.loadPatients(),
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: provider.searchResults.length,
                  itemBuilder: (context, index) {
                    final patient = provider.searchResults[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: DashboardCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.primary.withValues(
                              alpha: 0.1,
                            ),
                            foregroundColor: AppColors.primary,
                            child: Text(
                              patient.name[0].toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            patient.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${patient.age} yrs • ${patient.sex} | ${patient.phone}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: AppColors.textTertiary,
                          ),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    PatientDetailsScreen(patient: patient),
                              ),
                            ).then((_) => provider.loadPatients());
                          },
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      color: Theme.of(context).colorScheme.surface,
      child: SearchBarInput(
        controller: _searchController,
        hintText: 'Search by name or phone...',
        onChanged: (value) {
          _searchDebounce?.cancel();
          _searchDebounce = Timer(const Duration(milliseconds: 300), () {
            context.read<ClinicProvider>().searchPatients(value);
          });
        },
      ),
    );
  }
}

/// Preserves the state of a tab page when the user swipes away from it.
/// Provides a 0.97 scale-down animation on tap, with InkWell ripple feedback.
class _ScaleTapWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _ScaleTapWrapper({required this.child, required this.onTap});

  @override
  State<_ScaleTapWrapper> createState() => _ScaleTapWrapperState();
}

class _ScaleTapWrapperState extends State<_ScaleTapWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 80),
      reverseDuration: const Duration(milliseconds: 120),
      vsync: this,
    );
    _scale = Tween<double>(
      begin: 1.0,
      end: 0.97,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeIn));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) async {
        await _ctrl.reverse();
        widget.onTap();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

class _KeepAliveTab extends StatefulWidget {
  final Widget child;
  const _KeepAliveTab({required this.child});

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
