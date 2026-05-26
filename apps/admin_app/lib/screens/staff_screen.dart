import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import '../core/api_client.dart';

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  final _apiClient = AdminApiClient();
  List<StaffInvite> _invites = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadInvites();
  }

  Future<void> _loadInvites() async {
    setState(() => _loading = true);
    try {
      final res = await _apiClient.get('/invites');
      if (res != null && res['items'] != null) {
        setState(() {
          _invites = (res['items'] as List).map((e) => StaffInvite.fromMap(e)).toList();
        });
      }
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

  void _showCreateDialog() {
    final phoneController = TextEditingController();
    final roleController = TextEditingController(text: 'Doctor');
    final orgIdController = TextEditingController(text: '00000000-0000-0000-0000-000000000000');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invite Staff'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: phoneController, decoration: const InputDecoration(labelText: 'Phone Number')),
            TextField(controller: roleController, decoration: const InputDecoration(labelText: 'Role')),
            TextField(controller: orgIdController, decoration: const InputDecoration(labelText: 'Org ID')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await _apiClient.post('/invites', {
                  'phone': phoneController.text,
                  'role': roleController.text,
                  'org_id': orgIdController.text,
                });
                if (!mounted) return;
                Navigator.pop(context);
                _loadInvites();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
              }
            },
            child: const Text('Invite'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Staff & Invites')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _invites.length,
              itemBuilder: (context, index) {
                final invite = _invites[index];
                return ListTile(
                  title: Text(invite.phone),
                  subtitle: Text('Role: ${invite.role} | Status: ${invite.status}'),
                  trailing: const Icon(Icons.mail, color: Colors.blue),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateDialog,
        child: const Icon(Icons.person_add),
      ),
    );
  }
}
