import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

Widget _harness(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('AppCard', () {
    testWidgets('renders header, leading, child, footer and trailing slots', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const AppCard(
            header: Text('Header'),
            leading: Icon(Icons.star),
            trailing: Icon(Icons.more_vert),
            footer: Text('Footer'),
            child: Text('Body'),
          ),
        ),
      );

      expect(find.text('Header'), findsOneWidget);
      expect(find.text('Body'), findsOneWidget);
      expect(find.text('Footer'), findsOneWidget);
      expect(find.byIcon(Icons.star), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
    });

    testWidgets('honors color and borderColor overrides', (tester) async {
      await tester.pumpWidget(
        _harness(
          const AppCard(
            color: Colors.yellow,
            borderColor: Colors.red,
            child: Text('Tinted'),
          ),
        ),
      );

      final container = tester.widget<Container>(
        find
            .ancestor(of: find.text('Tinted'), matching: find.byType(Container))
            .first,
      );
      final decoration = container.decoration as BoxDecoration;
      expect(decoration.color, Colors.yellow);
      expect((decoration.border as Border).top.color, Colors.red);
    });

    testWidgets('invokes onTap and exposes a button semantic when tappable', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        _harness(
          AppCard(
            onTap: () => tapped = true,
            semanticLabel: 'Open details',
            child: const Text('Tap me'),
          ),
        ),
      );

      expect(
        tester.getSemantics(find.text('Tap me')),
        matchesSemantics(
          label: 'Open details',
          isButton: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(find.text('Tap me'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('has no button semantics when onTap is omitted', (
      tester,
    ) async {
      await tester.pumpWidget(_harness(const AppCard(child: Text('Static'))));
      expect(
        tester.getSemantics(find.text('Static')),
        matchesSemantics(label: 'Static'),
      );
    });
  });

  group('MetricCard', () {
    testWidgets('renders title/value/subtitle without a delta by default', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const MetricCard(
            title: 'Patients',
            value: '128',
            subtitle: 'this month',
            icon: Icons.people,
            iconColor: Colors.blue,
            iconBackgroundColor: Colors.blue,
          ),
        ),
      );

      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('128'), findsOneWidget);
      expect(find.text('this month'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward), findsNothing);
    });

    testWidgets('renders a positive delta with an up arrow', (tester) async {
      await tester.pumpWidget(
        _harness(
          const MetricCard(
            title: 'Revenue',
            value: '\$12k',
            icon: Icons.payments,
            iconColor: Colors.green,
            iconBackgroundColor: Colors.green,
            delta: '+12%',
          ),
        ),
      );

      expect(find.text('+12%'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    });

    testWidgets('renders a negative delta with a down arrow', (tester) async {
      await tester.pumpWidget(
        _harness(
          const MetricCard(
            title: 'No-shows',
            value: '4',
            icon: Icons.event_busy,
            iconColor: Colors.red,
            iconBackgroundColor: Colors.red,
            delta: '-2',
            deltaPositive: false,
          ),
        ),
      );

      expect(find.text('-2'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    });
  });

  group('ListItemCard', () {
    testWidgets('renders a default chevron when tappable with no trailing', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        _harness(
          ListItemCard(
            title: 'Ravi Kumar',
            subtitle: 'Age 40 · Male',
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Age 40 · Male'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);

      await tester.tap(find.text('Ravi Kumar'));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('omits the chevron when a custom trailing is given', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          ListItemCard(
            title: 'Appointment',
            trailing: const Icon(Icons.check_circle),
            onTap: () {},
          ),
        ),
      );

      expect(find.byIcon(Icons.chevron_right), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });

    testWidgets('no chevron and no crash when not tappable', (tester) async {
      await tester.pumpWidget(
        _harness(const ListItemCard(title: 'Read-only row')),
      );
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });
  });

  group('SectionCard', () {
    testWidgets('renders a title header, trailing action, and body', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          SectionCard(
            title: 'Vitals',
            trailing: TextButton(onPressed: () {}, child: const Text('See all')),
            child: const Text('120/80 mmHg'),
          ),
        ),
      );

      expect(find.text('Vitals'), findsOneWidget);
      expect(find.text('See all'), findsOneWidget);
      expect(find.text('120/80 mmHg'), findsOneWidget);
    });
  });

  group('DashboardCard backward compatibility', () {
    testWidgets('still renders child and responds to onTap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _harness(
          DashboardCard(onTap: () => tapped = true, child: const Text('Legacy')),
        ),
      );

      expect(find.text('Legacy'), findsOneWidget);
      await tester.tap(find.text('Legacy'));
      await tester.pump();
      expect(tapped, isTrue);
    });
  });
}
