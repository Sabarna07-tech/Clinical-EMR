import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import '../services/departments_service.dart';

class FacilitiesScreen extends StatefulWidget {
  const FacilitiesScreen({super.key, this.service});

  /// Injectable for tests; defaults to a real [DepartmentsService].
  final DepartmentsService? service;

  @override
  State<FacilitiesScreen> createState() => _FacilitiesScreenState();
}

class _FacilitiesScreenState extends State<FacilitiesScreen> {
  late final DepartmentsService _service = widget.service ?? DepartmentsService();
  List<Department> _departments = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDepartments();
  }

  Future<void> _loadDepartments() async {
    setState(() => _loading = true);
    try {
      final departments = await _service.list();
      setState(() {
        _departments = departments;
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

  void _showCreateDialog() {
    final nameController = TextEditingController();
    final orgIdController = TextEditingController(text: '00000000-0000-0000-0000-000000000000');
    final branchIdController = TextEditingController(text: '00000000-0000-0000-0000-000000000000');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Department'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Dept Name')),
            TextField(controller: orgIdController, decoration: const InputDecoration(labelText: 'Org ID')),
            TextField(controller: branchIdController, decoration: const InputDecoration(labelText: 'Branch ID')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await _service.create(
                  name: nameController.text,
                  orgId: orgIdController.text,
                  branchId: branchIdController.text,
                );
                if (!mounted) return;
                Navigator.pop(context);
                _loadDepartments();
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
      appBar: AppBar(title: const Text('Departments & Facilities')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _departments.length,
              itemBuilder: (context, index) {
                final dept = _departments[index];
                return ListTile(
                  title: Text(dept.name),
                  subtitle: Text('Branch: ${dept.branchId} | Code: ${dept.code ?? "N/A"}'),
                  trailing: Icon(
                    dept.isActive ? Icons.check_circle : Icons.cancel,
                    color: dept.isActive ? Colors.green : Colors.red,
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
