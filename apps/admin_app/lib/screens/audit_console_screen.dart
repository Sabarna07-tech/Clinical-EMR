import 'package:flutter/material.dart';
import '../services/audit_logs_service.dart';

class AuditConsoleScreen extends StatefulWidget {
  const AuditConsoleScreen({super.key, this.service});

  /// Injectable for tests; defaults to a real [AuditLogsService].
  final AuditLogsService? service;

  @override
  State<AuditConsoleScreen> createState() => _AuditConsoleScreenState();
}

class _AuditConsoleScreenState extends State<AuditConsoleScreen> {
  late final AuditLogsService _service = widget.service ?? AuditLogsService();
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;
  String _entityFilter = 'all';

  static const _entityTypes = [
    'all',
    'patient',
    'visit',
    'appointment',
    'prescription',
    'invoice',
    'staff',
  ];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _loading = true);
    try {
      final logs = await _service.list(entityFilter: _entityFilter);
      setState(() {
        _logs = logs;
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Audit Console'),
        actions: [
          DropdownButton<String>(
            value: _entityFilter,
            underline: const SizedBox.shrink(),
            items: _entityTypes
                .map((type) => DropdownMenuItem(value: type, child: Text(type)))
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() => _entityFilter = value);
              _loadLogs();
            },
          ),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadLogs),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _logs.isEmpty
              ? const Center(child: Text('No audit entries found.'))
              : ListView.builder(
                  itemCount: _logs.length,
                  itemBuilder: (context, index) {
                    final log = _logs[index];
                    final details = log['details'];
                    return ExpansionTile(
                      leading: const Icon(Icons.receipt_long),
                      title: Text('${log['action'] ?? 'action'} • ${log['entity_type'] ?? 'entity'}'),
                      subtitle: Text(
                        'Staff: ${log['staff_id'] ?? '—'} | ${log['created_at'] ?? ''}',
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Entity ID: ${log['entity_id'] ?? '—'}\nDetails: ${details ?? '{}'}',
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
    );
  }
}
