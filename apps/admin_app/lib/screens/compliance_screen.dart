import 'package:flutter/material.dart';
import '../services/compliance_service.dart';

class ComplianceScreen extends StatefulWidget {
  const ComplianceScreen({super.key, this.service});

  /// Injectable for tests; defaults to a real [ComplianceService].
  final ComplianceService? service;

  @override
  State<ComplianceScreen> createState() => _ComplianceScreenState();
}

class _ComplianceScreenState extends State<ComplianceScreen> {
  late final ComplianceService _service = widget.service ?? ComplianceService();
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;
  int _page = 1;
  int _total = 0;
  static const int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _loading = true);
    try {
      final page = await _service.loadAccessLogs(page: _page, size: _pageSize);
      setState(() {
        _total = page.total;
        _logs = page.items;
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

  @override
  Widget build(BuildContext context) {
    final totalPages = (_total / _pageSize).ceil().clamp(1, 9999);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Compliance — PHI Access Logs'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadLogs),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: _logs.isEmpty
                      ? const Center(child: Text('No access logs recorded.'))
                      : ListView.builder(
                          itemCount: _logs.length,
                          itemBuilder: (context, index) {
                            final log = _logs[index];
                            final isPatientAccess = log['patient_id'] != null;
                            return ListTile(
                              leading: Icon(
                                isPatientAccess ? Icons.folder_shared : Icons.admin_panel_settings,
                                color: isPatientAccess ? Colors.deepOrange : Colors.blueGrey,
                              ),
                              title: Text('${log['action'] ?? 'action'} • ${log['resource_type'] ?? 'resource'}'),
                              subtitle: Text(
                                [
                                  if (log['staff_id'] != null) 'Staff: ${log['staff_id']}',
                                  if (log['patient_id'] != null) 'Patient: ${log['patient_id']}',
                                  if (log['ip_address'] != null) 'IP: ${log['ip_address']}',
                                  '${log['created_at'] ?? ''}',
                                ].join(' | '),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        onPressed: _page > 1
                            ? () {
                                setState(() => _page--);
                                _loadLogs();
                              }
                            : null,
                      ),
                      Text('Page $_page of $totalPages ($_total entries)'),
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        onPressed: _page < totalPages
                            ? () {
                                setState(() => _page++);
                                _loadLogs();
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
