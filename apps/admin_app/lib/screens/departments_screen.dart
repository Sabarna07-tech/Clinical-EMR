import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import '../services/departments_service.dart';

class DepartmentsScreen extends StatefulWidget {
  const DepartmentsScreen({super.key, this.service});

  /// Injectable for tests; defaults to a real [DepartmentsService].
  final DepartmentsService? service;

  @override
  State<DepartmentsScreen> createState() => _DepartmentsScreenState();
}

class _DepartmentsScreenState extends State<DepartmentsScreen> {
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading departments: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _showCreateDepartmentDialog() {
    final nameController = TextEditingController();
    final codeController = TextEditingController();
    final branchIdController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Department'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Department Name')),
            TextField(controller: codeController, decoration: const InputDecoration(labelText: 'Code (e.g. CARD)')),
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
                  code: codeController.text,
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

  Future<void> _toggleActive(Department department) async {
    try {
      await _service.setActive(department.id, !department.isActive);
      _loadDepartments();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Departments')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDepartments,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _departments.length,
                itemBuilder: (context, index) {
                  final department = _departments[index];
                  return ListTile(
                    title: Text(department.name),
                    subtitle: Text('Code: ${department.code ?? '—'} | Branch: ${department.branchId}'),
                    trailing: IconButton(
                      icon: Icon(
                        department.isActive ? Icons.check_circle : Icons.cancel,
                        color: department.isActive ? Colors.green : Colors.red,
                      ),
                      tooltip: department.isActive ? 'Deactivate' : 'Activate',
                      onPressed: () => _toggleActive(department),
                    ),
                  );
                },
              ),
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateDepartmentDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
