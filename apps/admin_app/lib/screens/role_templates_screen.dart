import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import '../services/role_templates_service.dart';

class RoleTemplatesScreen extends StatefulWidget {
  const RoleTemplatesScreen({super.key, this.service});

  /// Injectable for tests; defaults to a real [RoleTemplatesService].
  final RoleTemplatesService? service;

  @override
  State<RoleTemplatesScreen> createState() => _RoleTemplatesScreenState();
}

class _RoleTemplatesScreenState extends State<RoleTemplatesScreen> {
  late final RoleTemplatesService _service = widget.service ?? RoleTemplatesService();
  List<RoleTemplate> _roles = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadRoles();
  }

  Future<void> _loadRoles() async {
    setState(() => _loading = true);
    try {
      final roles = await _service.list();
      setState(() {
        _roles = roles;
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

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Role Template'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Role Name')),
            TextField(controller: orgIdController, decoration: const InputDecoration(labelText: 'Org ID')),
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
                  permissions: {'can_manage_appointments': true}, // Dummy perms for now
                );
                if (!mounted) return;
                Navigator.pop(context);
                _loadRoles();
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
      appBar: AppBar(title: const Text('Role Templates')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: _roles.length,
              itemBuilder: (context, index) {
                final role = _roles[index];
                return ListTile(
                  title: Text(role.name),
                  subtitle: Text('System Role: ${role.isSystem} | Permissions: ${role.permissions.length}'),
                  trailing: const Icon(Icons.security, color: Colors.indigo),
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
