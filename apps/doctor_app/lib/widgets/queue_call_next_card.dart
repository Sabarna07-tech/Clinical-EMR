import 'dart:async';

import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';

import '../services/api_queue_service.dart';

/// Compact call-next / current-patient control for the doctor's day view:
/// who's currently being called/served, and a one-tap way to call the next
/// waiting token or advance the current one.
///
/// Polls `/v1/queue/now-serving` every few seconds (mirrors the ambulance
/// tracking screen's polling fallback — a WebSocket relay also exists
/// server-side for a future streaming upgrade).
class QueueCallNextCard extends StatefulWidget {
  const QueueCallNextCard({super.key, this.service});

  /// Injectable for tests; defaults to a real [ApiQueueService].
  final ApiQueueService? service;

  @override
  State<QueueCallNextCard> createState() => _QueueCallNextCardState();
}

class _QueueCallNextCardState extends State<QueueCallNextCard> {
  late final ApiQueueService _service = widget.service ?? ApiQueueService();
  QueueNowServing? _data;
  bool _loading = true;
  bool _acting = false;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final data = await _service.nowServing();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load the queue.';
      });
    }
  }

  Future<void> _callNext() async {
    final next = _data?.nextUp.isNotEmpty == true ? _data!.nextUp.first : null;
    if (next?.id == null || _acting) return;
    setState(() => _acting = true);
    try {
      await _service.callNext(next!.id!);
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _advance(String tokenId, String status) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await _service.updateStatus(tokenId, status);
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const DashboardCard(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return DashboardCard(child: Text(_error!));
    }

    final current = _data?.current;
    final hasNext = _data?.nextUp.isNotEmpty == true;

    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Queue', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          if (current == null)
            const Text('No one is currently being called.')
          else
            Row(
              children: [
                Text(
                  'Token #${current.tokenNumber}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.primary),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(current.patientName ?? 'Patient')),
                Text(current.status.toUpperCase()),
              ],
            ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              if (current == null)
                PrimaryButton(
                  text: 'Call next',
                  icon: Icons.campaign,
                  onPressed: hasNext && !_acting ? _callNext : null,
                )
              else if (current.status == 'called')
                PrimaryButton(
                  text: 'Start consult',
                  icon: Icons.play_arrow,
                  onPressed: _acting || current.id == null
                      ? null
                      : () => _advance(current.id!, 'in_service'),
                )
              else if (current.status == 'in_service')
                PrimaryButton(
                  text: 'Complete',
                  icon: Icons.check,
                  onPressed: _acting || current.id == null
                      ? null
                      : () => _advance(current.id!, 'completed'),
                ),
            ],
          ),
          if (hasNext) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${_data!.nextUp.length} waiting',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
