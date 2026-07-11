import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import '../services/fleet_service.dart';

/// Fleet Management: register / list / edit ambulances and toggle availability.
class FleetManagementScreen extends StatefulWidget {
  const FleetManagementScreen({super.key, this.service});

  /// Injectable for tests; defaults to a real [FleetService].
  final FleetService? service;

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen> {
  late final FleetService _service = widget.service ?? FleetService();
  List<Ambulance> _ambulances = [];
  bool _loading = true;

  static const _vehicleTypes = ['BLS', 'ALS', 'ICU', 'PTV', 'NEONATAL', 'MORTUARY'];

  @override
  void initState() {
    super.initState();
    _loadFleet();
  }

  Future<void> _loadFleet() async {
    setState(() => _loading = true);
    try {
      final ambulances = await _service.list();
      setState(() {
        _ambulances = ambulances;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showRegisterDialog() {
    final regController = TextEditingController();
    final driverNameController = TextEditingController();
    final driverPhoneController = TextEditingController();
    final baseFareController = TextEditingController(text: '500');
    final perKmController = TextEditingController(text: '15');
    String vehicleType = 'BLS';

    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Register Ambulance'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: regController,
                  decoration: const InputDecoration(labelText: 'Registration number'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: vehicleType,
                  decoration: const InputDecoration(labelText: 'Vehicle type'),
                  items: _vehicleTypes
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => vehicleType = v ?? 'BLS'),
                ),
                TextField(
                  controller: driverNameController,
                  decoration: const InputDecoration(labelText: 'Driver name'),
                ),
                TextField(
                  controller: driverPhoneController,
                  decoration: const InputDecoration(labelText: 'Driver phone'),
                ),
                TextField(
                  controller: baseFareController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Base fare'),
                ),
                TextField(
                  controller: perKmController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Per km rate'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  await _service.register(
                    registrationNumber: regController.text.trim(),
                    vehicleType: vehicleType,
                    driverName: driverNameController.text.trim(),
                    driverPhone: driverPhoneController.text.trim(),
                    baseFare:
                        double.tryParse(baseFareController.text.trim()) ?? 0,
                    perKmRate:
                        double.tryParse(perKmController.text.trim()) ?? 0,
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  _loadFleet();
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text('Error: $e')));
                }
              },
              child: const Text('Register'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setStatus(Ambulance amb, String status) async {
    try {
      await _service.setStatus(amb.id!, status);
      _loadFleet();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'available':
        return Colors.green;
      case 'on_trip':
        return Colors.blue;
      case 'maintenance':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fleet Management')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadFleet,
              child: _ambulances.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(child: Text('No ambulances registered yet.')),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: _ambulances.length,
                      itemBuilder: (context, index) {
                        final amb = _ambulances[index];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: ListItemCard(
                            animate: true,
                            index: index,
                            leading: CircleAvatar(
                              backgroundColor:
                                  _statusColor(amb.status).withValues(alpha: 0.15),
                              child: Icon(Icons.local_shipping,
                                  color: _statusColor(amb.status)),
                            ),
                            title: '${amb.registrationNumber} · ${amb.vehicleType}',
                            subtitle:
                                'Driver: ${amb.driverName ?? "—"} · '
                                '₹${amb.baseFare.toStringAsFixed(0)} + ₹${amb.perKmRate.toStringAsFixed(0)}/km\n'
                                'Status: ${amb.status}',
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) => _setStatus(amb, v),
                              itemBuilder: (context) => const [
                                PopupMenuItem(
                                    value: 'available', child: Text('Mark available')),
                                PopupMenuItem(
                                    value: 'maintenance',
                                    child: Text('Mark maintenance')),
                                PopupMenuItem(
                                    value: 'offline', child: Text('Mark offline')),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showRegisterDialog,
        icon: const Icon(Icons.add),
        label: const Text('Register'),
      ),
    );
  }
}
