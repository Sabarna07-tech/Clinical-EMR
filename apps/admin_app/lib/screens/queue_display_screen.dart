import 'dart:async';

import 'package:flutter/material.dart';
import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

import '../services/queue_service.dart';

/// Queue Display / Now-Serving console: who's currently being called, who's
/// next, and a quick "issue token" action for walk-ins.
///
/// Live updates via polling (mirrors the ambulance tracking screen's
/// approach) — a WebSocket relay also exists server-side
/// (`GET /v1/queue/ws`) for a future streaming upgrade.
class QueueDisplayScreen extends StatefulWidget {
  const QueueDisplayScreen({super.key, this.service, this.doctorId});

  /// Injectable for tests; defaults to a real [QueueService].
  final QueueService? service;

  /// Restrict the view to one doctor's queue; null shows the general queue.
  final String? doctorId;

  @override
  State<QueueDisplayScreen> createState() => _QueueDisplayScreenState();
}

class _QueueDisplayScreenState extends State<QueueDisplayScreen> {
  late final QueueService _service = widget.service ?? QueueService();
  // Bumped to force AsyncStateView to remount (and therefore refetch), same
  // pattern as branches_screen.dart.
  int _refreshGeneration = 0;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() => _refreshGeneration++);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<QueueNowServing> _load() => _service.nowServing(doctorId: widget.doctorId);

  Future<void> _callNext(String tokenId) async {
    try {
      await _service.callNext(tokenId);
      if (mounted) setState(() => _refreshGeneration++);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _showIssueTokenDialog() {
    final nameController = TextEditingController();
    var priority = 'normal';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Issue token'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Patient name'),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButton<String>(
                value: priority,
                isExpanded: true,
                items: const [
                  DropdownMenuItem(value: 'normal', child: Text('Normal')),
                  DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                ],
                onChanged: (value) => setDialogState(() => priority = value ?? 'normal'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                try {
                  await _service.issueToken(
                    doctorId: widget.doctorId,
                    patientName: name,
                    priority: priority,
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  setState(() => _refreshGeneration++);
                } catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                }
              },
              child: const Text('Issue'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Queue Display'),
        actions: [
          IconButton(
            onPressed: () => setState(() => _refreshGeneration++),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncStateView<QueueNowServing>(
        key: ValueKey(_refreshGeneration),
        fetch: _load,
        isEmpty: (data) => data.current == null && data.nextUp.isEmpty,
        emptyMessage: 'No one in the queue right now.',
        errorMessage: 'Could not load the queue. Please try again.',
        builder: (context, data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text('Now serving', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            if (data.current == null)
              const AppCard(child: Text('No one is currently being called.'))
            else
              _CurrentTokenCard(token: data.current!),
            const SizedBox(height: AppSpacing.lg),
            Text('Next up', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            if (data.nextUp.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Text('Nobody waiting.'),
              )
            else
              for (var i = 0; i < data.nextUp.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: ListItemCard(
                    animate: true,
                    index: i,
                    title:
                        'Token #${data.nextUp[i].tokenNumber} · ${data.nextUp[i].patientName ?? "Patient"}',
                    subtitle: data.nextUp[i].priority == 'urgent' ? 'Urgent' : 'Waiting',
                    trailing: TextButton(
                      onPressed: data.nextUp[i].id == null
                          ? null
                          : () => _callNext(data.nextUp[i].id!),
                      child: const Text('Call'),
                    ),
                  ),
                ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showIssueTokenDialog,
        tooltip: 'Issue token',
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _CurrentTokenCard extends StatelessWidget {
  const _CurrentTokenCard({required this.token});

  final QueueToken token;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      header: Row(
        children: [
          Text('Token #${token.tokenNumber}', style: Theme.of(context).textTheme.headlineSmall),
          const Spacer(),
          Chip(label: Text(token.status.toUpperCase())),
        ],
      ),
      child: Text(token.patientName ?? 'Patient'),
    );
  }
}
