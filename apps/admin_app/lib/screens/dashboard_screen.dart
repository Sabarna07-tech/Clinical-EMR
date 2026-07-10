import 'package:flutter/material.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import '../core/api_client.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _apiClient = AdminApiClient();
  bool _loading = true;
  String? _error;

  int _branchCount = 0;
  int _departmentCount = 0;
  int _roomCount = 0;
  int _inviteCount = 0;
  int _pendingInviteCount = 0;
  List<Map<String, dynamic>> _recentAccessLogs = [];

  @override
  void initState() {
    super.initState();
    _loadMetrics();
  }

  int _totalOf(dynamic res) {
    if (res is Map && res['total'] is int) return res['total'] as int;
    return 0;
  }

  Future<void> _loadMetrics() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _apiClient.get('/branches?size=1'),
        _apiClient.get('/departments?size=1'),
        _apiClient.get('/rooms?size=1'),
        _apiClient.get('/invites?size=100'),
        _apiClient.get('/compliance/access-logs?size=5'),
      ]);

      final invitesRes = results[3];
      final inviteItems = (invitesRes is Map && invitesRes['items'] is List)
          ? (invitesRes['items'] as List)
          : const [];

      final logsRes = results[4];
      final logItems = (logsRes is Map && logsRes['items'] is List)
          ? (logsRes['items'] as List)
          : const [];

      setState(() {
        _branchCount = _totalOf(results[0]);
        _departmentCount = _totalOf(results[1]);
        _roomCount = _totalOf(results[2]);
        _inviteCount = _totalOf(results[3]);
        _pendingInviteCount = inviteItems
            .whereType<Map>()
            .where((item) => item['status'] == 'pending')
            .length;
        _recentAccessLogs =
            logItems.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Overview'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadMetrics),
        ],
      ),
      body: _loading
          ? const _DashboardLoadingSkeleton()
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.cloud_off, size: 48),
                      const SizedBox(height: 8),
                      Text('Could not load dashboard: $_error'),
                      const SizedBox(height: 8),
                      ElevatedButton(onPressed: _loadMetrics, child: const Text('Retry')),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        SizedBox(
                          width: 200,
                          child: MetricCard(
                            title: 'Branches',
                            value: '$_branchCount',
                            icon: Icons.store,
                            iconColor: Colors.blue,
                            iconBackgroundColor: Colors.blue.withValues(alpha: 0.12),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: MetricCard(
                            title: 'Departments',
                            value: '$_departmentCount',
                            icon: Icons.account_tree,
                            iconColor: Colors.teal,
                            iconBackgroundColor: Colors.teal.withValues(alpha: 0.12),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: MetricCard(
                            title: 'Rooms',
                            value: '$_roomCount',
                            icon: Icons.meeting_room,
                            iconColor: Colors.orange,
                            iconBackgroundColor: Colors.orange.withValues(alpha: 0.12),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: MetricCard(
                            title: 'Staff Invites',
                            value: '$_inviteCount',
                            icon: Icons.people,
                            iconColor: Colors.purple,
                            iconBackgroundColor: Colors.purple.withValues(alpha: 0.12),
                          ),
                        ),
                        SizedBox(
                          width: 200,
                          child: MetricCard(
                            title: 'Pending Invites',
                            value: '$_pendingInviteCount',
                            icon: Icons.hourglass_top,
                            iconColor: Colors.red,
                            iconBackgroundColor: Colors.red.withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text('Recent Access Activity', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    if (_recentAccessLogs.isEmpty)
                      const EmptyStateCard(
                        icon: Icons.shield_outlined,
                        title: 'No access activity recorded yet',
                        message: 'Staff actions across branches will show up here.',
                      )
                    else
                      ..._recentAccessLogs.map(
                        (log) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ListItemCard(
                            leading: const Icon(Icons.history),
                            title: '${log['action'] ?? 'action'} • ${log['resource_type'] ?? 'resource'}',
                            subtitle: 'Staff: ${log['staff_id'] ?? '—'} | ${log['created_at'] ?? ''}',
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _DashboardLoadingSkeleton extends StatelessWidget {
  const _DashboardLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: List.generate(
            5,
            (_) => const ShimmerLoading(width: 200, height: 84),
          ),
        ),
        const SizedBox(height: 24),
        const ShimmerLoading(height: 24, width: 220),
        const SizedBox(height: 8),
        ...List.generate(
          3,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: ShimmerLoading(height: 64),
          ),
        ),
      ],
    );
  }
}
