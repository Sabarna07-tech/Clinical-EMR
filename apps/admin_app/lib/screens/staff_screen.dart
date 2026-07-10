import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import '../core/api_client.dart';

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  final _apiClient = AdminApiClient();
  // Bumped to force AsyncStateView to remount (and therefore refetch) after a
  // mutation, since it otherwise only refetches on its own internal Retry tap.
  int _refreshGeneration = 0;

  Future<List<StaffInvite>> _loadInvites() async {
    final res = await _apiClient.get('/invites');
    final items = res != null ? res['items'] as List? : null;
    if (items == null) return const [];
    return items.map((e) => StaffInvite.fromMap(e)).toList();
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
                setState(() => _refreshGeneration++);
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
      body: AsyncStateView<List<StaffInvite>>(
        key: ValueKey(_refreshGeneration),
        fetch: _loadInvites,
        emptyMessage: 'No staff invites yet. Tap + to invite someone.',
        errorMessage: 'Could not load staff invites. Please try again.',
        builder: (context, invites) => ListView.builder(
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: invites.length,
          itemBuilder: (context, index) {
            final invite = invites[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ListItemCard(
                animate: true,
                index: index,
                leading: const Icon(Icons.mail, color: Colors.blue),
                title: invite.phone,
                subtitle: 'Role: ${invite.role} | Status: ${invite.status}',
              ),
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateDialog,
        child: const Icon(Icons.person_add),
      ),
    );
  }
}
