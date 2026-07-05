import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import '../core/api_client.dart';

/// Dispatch Console: incoming requests, assign an ambulance, advance status,
/// and watch the fleet.
class DispatchConsoleScreen extends StatefulWidget {
  const DispatchConsoleScreen({super.key, this.apiClient});

  /// Injectable for tests; defaults to a real [AdminApiClient].
  final AdminApiClient? apiClient;

  @override
  State<DispatchConsoleScreen> createState() => _DispatchConsoleScreenState();
}

class _DispatchConsoleScreenState extends State<DispatchConsoleScreen> {
  late final AdminApiClient _apiClient = widget.apiClient ?? AdminApiClient();
  List<AmbulanceRequest> _requests = [];
  List<Ambulance> _fleet = [];
  bool _loading = true;

  // Next forward status in the CAD lifecycle.
  static const Map<String, String> _nextStatus = {
    'assigned': 'dispatched',
    'dispatched': 'en_route_to_pickup',
    'en_route_to_pickup': 'arrived_at_pickup',
    'arrived_at_pickup': 'patient_loaded',
    'patient_loaded': 'en_route_to_destination',
    'en_route_to_destination': 'completed',
  };

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final reqRes = await _apiClient.get('/ambulance-requests');
      final fleetRes = await _apiClient.get('/ambulances');
      setState(() {
        _requests = ((reqRes?['items'] as List?) ?? [])
            .map((e) => AmbulanceRequest.fromMap(e))
            .toList();
        _fleet = ((fleetRes?['items'] as List?) ?? [])
            .map((e) => Ambulance.fromMap(e))
            .toList();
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

  Future<void> _assign(AmbulanceRequest req) async {
    final available =
        _fleet.where((a) => a.status == 'available' && a.isActive).toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No available ambulances.')),
      );
      return;
    }
    final chosen = await showDialog<Ambulance>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Assign ambulance'),
        children: available
            .map((a) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, a),
                  child: Text('${a.registrationNumber} · ${a.vehicleType}'),
                ))
            .toList(),
      ),
    );
    if (chosen == null) return;
    try {
      await _apiClient.patchV1(
        '/ambulance/requests/${req.id}/assign',
        {'ambulance_id': chosen.id},
      );
      _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _advance(AmbulanceRequest req) async {
    final next = _nextStatus[req.status];
    if (next == null) return;
    try {
      await _apiClient.patchV1(
        '/ambulance/requests/${req.id}/status',
        {'status': next},
      );
      _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Widget _requestCard(AmbulanceRequest req) {
    final canAssign = req.status == 'requested';
    final next = _nextStatus[req.status];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(req.priority.toUpperCase()),
                  backgroundColor: req.priority == 'critical'
                      ? Colors.red.shade100
                      : req.priority == 'high'
                          ? Colors.orange.shade100
                          : Colors.grey.shade200,
                ),
                const SizedBox(width: 8),
                Text('${req.vehicleType} · ${req.requestType}'),
                const Spacer(),
                Text(req.status,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 6),
            Text('Pickup: ${req.pickupAddress}'),
            if (req.destinationAddress != null)
              Text('Destination: ${req.destinationAddress}'),
            if (req.chiefComplaint != null)
              Text('Complaint: ${req.chiefComplaint}'),
            Text('Contact: ${req.contactPhone}'),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (canAssign)
                  ElevatedButton.icon(
                    onPressed: () => _assign(req),
                    icon: const Icon(Icons.local_shipping),
                    label: const Text('Assign'),
                  ),
                if (next != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => _advance(req),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text('→ ${next.replaceAll('_', ' ')}'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _requests.where((r) => r.isActive).toList();
    final done = _requests.where((r) => r.isTerminal).toList();
    final availableCount =
        _fleet.where((a) => a.status == 'available').length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dispatch Console'),
        actions: [
          IconButton(onPressed: _loadAll, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Fleet: ${_fleet.length} total · $availableCount available',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Text('Active requests',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  if (active.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('No active requests.'),
                    )
                  else
                    ...active.map(_requestCard),
                  if (done.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Text('Completed / cancelled',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    ...done.map(_requestCard),
                  ],
                ],
              ),
            ),
    );
  }
}
