import 'dart:async';

import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';

import '../services/api_queue_service.dart';

/// "Your token #N — position X, ~Y min" — shown on the home dashboard only
/// when the patient has an active queue token for today.
///
/// Polls `/v1/queue/tokens/me` every few seconds for a live position/wait
/// update (mirrors the ambulance tracking screen's polling fallback — a
/// WebSocket relay also exists server-side for a future streaming upgrade).
/// Renders nothing once there's no token to show (no token issued, or it
/// reached a terminal status), so it never displaces dashboard content
/// on an ordinary day.
class MyQueueTokenCard extends StatefulWidget {
  const MyQueueTokenCard({super.key, this.service});

  /// Injectable for tests; defaults to a real [ApiQueueService].
  final ApiQueueService? service;

  @override
  State<MyQueueTokenCard> createState() => _MyQueueTokenCardState();
}

class _MyQueueTokenCardState extends State<MyQueueTokenCard> {
  late final ApiQueueService _service = widget.service ?? ApiQueueService();
  QueueToken? _token;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final token = await _service.myToken();
    if (!mounted) return;
    setState(() => _token = token);
    if (token != null && token.isTerminal) {
      _pollTimer?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final token = _token;
    if (token == null || !token.isActive) return const SizedBox.shrink();

    final position = token.position ?? 0;
    final wait = token.estimatedWaitMinutes;
    final statusLine = position == 0
        ? "You're next"
        : '$position ${position == 1 ? 'person' : 'people'} ahead of you';

    return Column(
      children: [
        DashboardCard(
          color: AppColors.primary,
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.confirmation_number, color: AppColors.textInverse),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Your token',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(color: AppColors.textInverse),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                '#${token.tokenNumber}',
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(color: AppColors.textInverse),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                statusLine,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppColors.textInverse.withValues(alpha: 0.9)),
              ),
              if (wait != null && wait > 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '~${wait.toStringAsFixed(0)} min wait',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.textInverse.withValues(alpha: 0.85)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}
