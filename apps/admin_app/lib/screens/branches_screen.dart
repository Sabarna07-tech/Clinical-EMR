import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import '../core/api_client.dart';

class BranchesScreen extends StatefulWidget {
  const BranchesScreen({super.key});

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  final _apiClient = AdminApiClient();
  List<Branch> _branches = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    setState(() => _loading = true);
    try {
      final res = await _apiClient.get('/branches');
      if (res != null && res['items'] != null) {
        setState(() {
          _branches = (res['items'] as List).map((e) => Branch.fromMap(e)).toList();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading branches: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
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
                _loadBranches();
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _branches.length,
              itemBuilder: (context, index) {
                final branch = _branches[index];
                return ListTile(
                  title: Text(branch.name),
                  subtitle: Text('ID: ${branch.id} | Org: ${branch.orgId}'),
                  trailing: Icon(
                    branch.isActive ? Icons.check_circle : Icons.cancel,
                    color: branch.isActive ? Colors.green : Colors.red,
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateBranchDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
