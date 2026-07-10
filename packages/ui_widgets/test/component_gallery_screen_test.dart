import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

void main() {
  testWidgets('renders every card section and the tap counter increments', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ComponentGalleryScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Design System Gallery'), findsOneWidget);
    expect(find.text('AppCard'), findsOneWidget);

    expect(find.textContaining('Tapped 0 time'), findsOneWidget);
    await tester.tap(find.text('Tap this card'));
    await tester.pump();
    expect(find.textContaining('Tapped 1 time'), findsOneWidget);

    // The rest of the catalog is reachable by scrolling — the gallery is one
    // long list, not a set of always-visible sections.
    final scrollable = find.byType(Scrollable).first;
    for (final section in [
      'MetricCard',
      'ListItemCard',
      'SectionCard',
      'EmptyStateCard',
      'ShimmerLoading',
    ]) {
      await tester.dragUntilVisible(
        find.text(section),
        scrollable,
        const Offset(0, -200),
      );
      expect(find.text(section), findsOneWidget);
    }

    // Flush the EmptyStateCard section's delayed entrance-animation timer
    // before the test ends (a bounded pump, not pumpAndSettle — the
    // ShimmerLoading section runs an infinite repeat() animation that would
    // never let pumpAndSettle terminate).
    await tester.pump(const Duration(milliseconds: 150));
  });
}
