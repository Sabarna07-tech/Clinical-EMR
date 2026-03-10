import 'package:flutter/material.dart';
import '../services/analytics_service.dart';
import 'patient_details_screen.dart';
import '../services/database_helper.dart';

class FollowUpDueScreen extends StatefulWidget {
  const FollowUpDueScreen({Key? key}) : super(key: key);

  @override
  State<FollowUpDueScreen> createState() => _FollowUpDueScreenState();
}

class _FollowUpDueScreenState extends State<FollowUpDueScreen> {
  List<Map<String, dynamic>> _followUps = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await AnalyticsService.followUpDueList();
    if (mounted) setState(() { _followUps = data; _isLoading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Follow-Up Due')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _followUps.isEmpty
              ? const Center(child: Text('No follow-ups due', style: TextStyle(fontSize: 16, color: Colors.grey)))
              : ListView.builder(
                  itemCount: _followUps.length,
                  padding: const EdgeInsets.all(12),
                  itemBuilder: (_, i) {
                    final f = _followUps[i];
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.event_repeat)),
                        title: Text(
                          f['patient_name'] as String? ?? 'Unknown',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${f['appointment_date']} at ${f['appointment_time']}\n${f['patient_phone'] ?? ''}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () async {
                          final patientId = f['patient_id'] as int;
                          final patients = await DatabaseHelper.instance.getAllPatients();
                          final match = patients.where((p) => p.patientId == patientId);
                          if (match.isNotEmpty && mounted) {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PatientDetailsScreen(patient: match.first),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
