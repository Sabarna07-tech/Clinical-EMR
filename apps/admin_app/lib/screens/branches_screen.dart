import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import '../core/api_client.dart';

class BranchesScreen extends StatefulWidget {
  const BranchesScreen({super.key});

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  final _apiClient = AdminApiClient();
  // Bumped to force AsyncStateView to remount (and therefore refetch) after a
  // mutation, since it otherwise only refetches on its own internal Retry tap.
  int _refreshGeneration = 0;

  Future<List<Branch>> _loadBranches() async {
    final res = await _apiClient.get('/branches');
    final items = res != null ? res['items'] as List? : null;
    if (items == null) return const [];
    return items.map((e) => Branch.fromMap(e)).toList();
  }

  void _showCreateBranchDialog() {
    final nameController = TextEditingController();
    // Dummy org_id for now, in a real app this would come from AuthProvider / context
    final orgIdController = TextEditingController(text: '00000000-0000-0000-0000-000000000000'); 

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Branch'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Branch Name')),
            TextField(controller: orgIdController, decoration: const InputDecoration(labelText: 'Org ID')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await _apiClient.post('/branches', {
                  'name': nameController.text,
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
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Branches')),
      body: AsyncStateView<List<Branch>>(
        key: ValueKey(_refreshGeneration),
        fetch: _loadBranches,
        emptyMessage: 'No branches yet. Tap + to create one.',
        errorMessage: 'Could not load branches. Please try again.',
        builder: (context, branches) => ListView.builder(
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: branches.length,
          itemBuilder: (context, index) {
            final branch = branches[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: ListItemCard(
                animate: true,
                index: index,
                title: branch.name,
                subtitle: 'ID: ${branch.id} | Org: ${branch.orgId}',
                trailing: Icon(
                  branch.isActive ? Icons.check_circle : Icons.cancel,
                  color: branch.isActive ? AppColors.success : AppColors.error,
                ),
              ),
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateBranchDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
