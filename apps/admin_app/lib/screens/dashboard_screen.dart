import 'package:flutter/material.dart';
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
          ? const Center(child: CircularProgressIndicator())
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
                        _MetricCard(label: 'Branches', value: '$_branchCount', icon: Icons.store, color: Colors.blue),
                        _MetricCard(label: 'Departments', value: '$_departmentCount', icon: Icons.account_tree, color: Colors.teal),
                        _MetricCard(label: 'Rooms', value: '$_roomCount', icon: Icons.meeting_room, color: Colors.orange),
                        _MetricCard(label: 'Staff Invites', value: '$_inviteCount', icon: Icons.people, color: Colors.purple),
                        _MetricCard(label: 'Pending Invites', value: '$_pendingInviteCount', icon: Icons.hourglass_top, color: Colors.red),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text('Recent Access Activity', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    if (_recentAccessLogs.isEmpty)
                      const Card(
                        child: ListTile(
                          leading: Icon(Icons.shield),
                          title: Text('No access activity recorded yet'),
                        ),
                      )
                    else
                      ..._recentAccessLogs.map(
                        (log) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.history),
                            title: Text('${log['action'] ?? 'action'} • ${log['resource_type'] ?? 'resource'}'),
                            subtitle: Text(
                              'Staff: ${log['staff_id'] ?? '—'} | ${log['created_at'] ?? ''}',
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value, style: Theme.of(context).textTheme.headlineSmall),
                    Text(label, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
