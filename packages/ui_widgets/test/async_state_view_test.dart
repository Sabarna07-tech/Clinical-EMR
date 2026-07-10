import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

Widget _harness(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('shows a loading indicator while the fetch is pending', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        AsyncStateView<List<String>>(
          fetch: () => Future.delayed(
            const Duration(milliseconds: 50),
            () => ['a'],
          ),
          builder: (context, data) => Text(data.join(',')),
        ),
      ),
    );

    // Before the delayed future resolves: loading, not content or error.
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('a'), findsNothing);

    await tester.pumpAndSettle();
  });

  testWidgets('renders the success builder with non-empty data', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        AsyncStateView<List<String>>(
          fetch: () async => ['Appointment A', 'Appointment B'],
          builder: (context, data) => Column(
            children: data.map(Text.new).toList(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Appointment A'), findsOneWidget);
    expect(find.text('Appointment B'), findsOneWidget);
  });

  testWidgets('renders the empty state for an empty list, not the builder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        AsyncStateView<List<String>>(
          fetch: () async => <String>[],
          builder: (context, data) => const Text('should not render'),
          emptyMessage: 'No visits yet',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No visits yet'), findsOneWidget);
    expect(find.text('should not render'), findsNothing);
  });

  testWidgets(
    'renders a friendly error + Retry on failure, never the raw exception',
    (tester) async {
      await tester.pumpWidget(
        _harness(
          AsyncStateView<List<String>>(
            fetch: () async =>
                throw Exception('SECRET_INTERNAL_STACK_DETAIL'),
            builder: (context, data) => const Text('should not render'),
            errorMessage: 'Could not load your visits.',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load your visits.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.textContaining('SECRET_INTERNAL_STACK_DETAIL'), findsNothing);
    },
  );

  testWidgets('tapping Retry re-invokes fetch and recovers to success', (
    tester,
  ) async {
    var attempt = 0;

    await tester.pumpWidget(
      _harness(
        AsyncStateView<List<String>>(
          fetch: () async {
            attempt++;
            if (attempt == 1) {
              throw Exception('first attempt fails');
            }
            return ['Recovered'];
          },
          builder: (context, data) => Text(data.first),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // First attempt failed: error + Retry shown.
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Recovered'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    // Second attempt (triggered by Retry) succeeds.
    expect(attempt, 2);
    expect(find.text('Recovered'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
}
