import 'package:flutter/material.dart';
import '../services/database_helper.dart';
import 'appointment_request_inbox_screen.dart';
import 'record_intake_center_screen.dart';
import 'follow_up_due_screen.dart';
import 'daily_summary_screen.dart';
import 'slot_management_screen.dart';

class WorkflowHubScreen extends StatefulWidget {
  const WorkflowHubScreen({Key? key}) : super(key: key);

  @override
  State<WorkflowHubScreen> createState() => _WorkflowHubScreenState();
}

class _WorkflowHubScreenState extends State<WorkflowHubScreen> {
  int _pendingRequests = 0;
  int _pendingRecords = 0;
  int _unreviewedVitals = 0;
  int _todaysComms = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    final req = await DatabaseHelper.instance.getPendingRequestCount();
    final rec = await DatabaseHelper.instance.getPendingInboundRecordCount();
    final vit = await DatabaseHelper.instance.getUnreviewedVitalsCount();
    final glc = await DatabaseHelper.instance.getUnreviewedGlucoseCount();
    final com = await DatabaseHelper.instance.getTodaysCommunicationCount();
    if (mounted) setState(() {
      _pendingRequests = req;
      _pendingRecords = rec;
      _unreviewedVitals = vit + glc;
      _todaysComms = com;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    final items = <_WorkflowItem>[
      _WorkflowItem(
        icon: Icons.inbox, color: Colors.orange, title: 'Appointment Requests',
        subtitle: 'Review and approve patient booking requests',
        badge: _pendingRequests,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppointmentRequestInboxScreen())).then((_) => _loadCounts()),
      ),
      _WorkflowItem(
        icon: Icons.cloud_download, color: Colors.purple, title: 'Record Intake Center',
        subtitle: 'Review records uploaded by patients',
        badge: _pendingRecords,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecordIntakeCenterScreen())).then((_) => _loadCounts()),
      ),
      _WorkflowItem(
        icon: Icons.replay, color: Colors.blue, title: 'Follow-Ups Due',
        subtitle: 'Patients requiring follow-up attention',
        badge: 0,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FollowUpDueScreen())),
      ),
      _WorkflowItem(
        icon: Icons.summarize, color: Colors.teal, title: 'Daily Summary',
        subtitle: 'View today\'s activity summary',
        badge: 0,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DailySummaryScreen())),
      ),
      _WorkflowItem(
        icon: Icons.schedule, color: Colors.green, title: 'Slot Management',
        subtitle: 'Manage availability and working hours',
        badge: 0,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SlotManagementScreen())),
      ),
    ];

    final hasWorkflow = _pendingRequests > 0 || _pendingRecords > 0 || _unreviewedVitals > 0 || _todaysComms > 0;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!hasWorkflow)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Column(children: [
                Icon(Icons.check_circle_outline, size: 48, color: Colors.green.shade400),
                const SizedBox(height: 8),
                Text('All caught up!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green.shade800)),
                const SizedBox(height: 4),
                Text('No pending workflow items right now.', style: TextStyle(color: Colors.green.shade600)),
              ]),
            ),
          Expanded(
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (ctx, i) {
                final item = items[i];
                return Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    leading: CircleAvatar(
                      backgroundColor: item.color.withOpacity(0.15),
                      child: Icon(item.icon, color: item.color),
                    ),
                    title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(item.subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    trailing: item.badge > 0
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: item.color, borderRadius: BorderRadius.circular(12)),
                          child: Text('${item.badge}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                        )
                      : Icon(Icons.chevron_right, color: Colors.grey.shade400),
                    onTap: item.onTap,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkflowItem {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final int badge;
  final VoidCallback onTap;
  const _WorkflowItem({required this.icon, required this.color, required this.title, required this.subtitle, required this.badge, required this.onTap});
}
