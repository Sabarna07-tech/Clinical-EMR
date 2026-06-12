import 'package:flutter/material.dart';
import '../core/api_client.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with SingleTickerProviderStateMixin {
  final _apiClient = AdminApiClient();
  late final TabController _tabController;

  List<Map<String, dynamic>> _attendance = [];
  List<Map<String, dynamic>> _shifts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _itemsOf(dynamic res) {
    if (res is Map && res['items'] is List) {
      return (res['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _apiClient.get('/attendance?size=100'),
        _apiClient.get('/shifts?size=100'),
      ]);
      setState(() {
        _attendance = _itemsOf(results[0]);
        _shifts = _itemsOf(results[1]);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'present':
        return Colors.green;
      case 'late':
        return Colors.orange;
      case 'absent':
        return Colors.red;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance & Shifts'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Attendance Logs'),
            Tab(text: 'Shifts'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _attendance.isEmpty
                    ? const Center(child: Text('No attendance entries.'))
                    : ListView.builder(
                        itemCount: _attendance.length,
                        itemBuilder: (context, index) {
                          final entry = _attendance[index];
                          final status = '${entry['status'] ?? 'unknown'}';
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: _statusColor(status).withValues(alpha: 0.15),
                              child: Icon(Icons.badge, color: _statusColor(status)),
                            ),
                            title: Text('Staff: ${entry['staff_id'] ?? '—'}'),
                            subtitle: Text(
                              'In: ${entry['check_in'] ?? '—'} | Out: ${entry['check_out'] ?? '—'}',
                            ),
                            trailing: Chip(
                              label: Text(status),
                              backgroundColor: _statusColor(status).withValues(alpha: 0.15),
                            ),
                          );
                        },
                      ),
                _shifts.isEmpty
                    ? const Center(child: Text('No shifts configured.'))
                    : ListView.builder(
                        itemCount: _shifts.length,
                        itemBuilder: (context, index) {
                          final shift = _shifts[index];
                          return ListTile(
                            leading: const Icon(Icons.schedule),
                            title: Text('${shift['name'] ?? 'Shift'}'),
                            subtitle: Text(
                              'Staff: ${shift['staff_id'] ?? '—'} | ${shift['start_time'] ?? ''} - ${shift['end_time'] ?? ''}',
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
