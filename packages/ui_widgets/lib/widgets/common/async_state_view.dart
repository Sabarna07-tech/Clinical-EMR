import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_spacing.dart';
import 'buttons.dart';

/// Renders the three states of an async fetch — loading, empty, and
/// error-with-retry — around a builder for the success state, so screens don't
/// each have to hand-roll (or skip) this handling.
///
/// A failed fetch (a dropped connection, an expired session, a 500) never
/// renders a blank or broken screen: it shows a friendly [errorMessage] and a
/// Retry button that re-invokes [fetch]. [errorMessage] is deliberately a
/// fixed, friendly string — callers should never interpolate a raw exception
/// or stack trace into it.
///
/// [fetch] is called once when the widget is first built, and again whenever
/// Retry is tapped. If the screen's underlying "what to fetch" can change
/// (e.g. viewing a different patient), give the [AsyncStateView] a `key` that
/// captures that identity (e.g. `ValueKey(patientId)`) so Flutter mounts a
/// fresh instance — and therefore a fresh fetch — when it changes.
class AsyncStateView<T> extends StatefulWidget {
  const AsyncStateView({
    super.key,
    required this.fetch,
    required this.builder,
    this.isEmpty,
    this.emptyBuilder,
    this.emptyMessage = 'Nothing to show yet.',
    this.errorMessage = 'Something went wrong. Please try again.',
    this.loadingBuilder,
  });

  /// Performs the fetch. Re-invoked on first build and on every Retry tap.
  final Future<T> Function() fetch;

  /// Builds the success view once data has loaded.
  final Widget Function(BuildContext context, T data) builder;

  /// Returns true if [data] should be treated as "nothing to show" rather than
  /// handed to [builder]. Defaults to `isEmpty` for [Iterable]/[Map] data and
  /// `false` (never empty) for anything else.
  final bool Function(T data)? isEmpty;

  /// Custom empty-state view. Defaults to a centered [emptyMessage].
  final WidgetBuilder? emptyBuilder;

  final String emptyMessage;

  /// Friendly message shown on failure. Never the raw exception or stack —
  /// pass a fixed, user-facing string.
  final String errorMessage;

  /// Custom loading view. Defaults to a centered spinner.
  final WidgetBuilder? loadingBuilder;

  @override
  State<AsyncStateView<T>> createState() => _AsyncStateViewState<T>();
}

class _AsyncStateViewState<T> extends State<AsyncStateView<T>> {
  late Future<T> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.fetch();
  }

  void _retry() {
    setState(() {
      _future = widget.fetch();
    });
  }

  bool _dataIsEmpty(T data) {
    final predicate = widget.isEmpty;
    if (predicate != null) return predicate(data);
    if (data is Iterable) return data.isEmpty;
    if (data is Map) return data.isEmpty;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return widget.loadingBuilder?.call(context) ??
              const _AsyncLoadingView();
        }
        if (snapshot.hasError) {
          return _AsyncErrorView(message: widget.errorMessage, onRetry: _retry);
        }

        final data = snapshot.data;
        if (data == null || _dataIsEmpty(data)) {
          return widget.emptyBuilder?.call(context) ??
              _AsyncEmptyView(message: widget.emptyMessage);
        }
        return widget.builder(context, data);
      },
    );
  }
}

class _AsyncLoadingView extends StatelessWidget {
  const _AsyncLoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: CircularProgressIndicator(),
      ),
    );
  }
}

class _AsyncEmptyView extends StatelessWidget {
  const _AsyncEmptyView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.inbox_outlined,
              size: 40,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _AsyncErrorView extends StatelessWidget {
  const _AsyncErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40, color: AppColors.error),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.md),
            SecondaryButton(
              text: 'Retry',
              icon: Icons.refresh,
              isFullWidth: false,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
