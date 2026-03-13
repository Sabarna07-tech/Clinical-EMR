import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_emr/screens/local_integration_simulator_screen.dart';

void main() {
  group('LocalIntegrationSimulatorScreen', () {
    testWidgets('should render simulator screen with tabs', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Check if app bar exists
      expect(find.text('Integration Simulator'), findsOneWidget);

      // Check if tabs exist
      expect(find.text('Patient Profile'), findsOneWidget);
      expect(find.text('Appointment'), findsOneWidget);
      expect(find.text('Record'), findsOneWidget);
      expect(find.text('Vitals'), findsOneWidget);
      expect(find.text('Reminder'), findsOneWidget);
    });

    testWidgets('should show patient profile tab content', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // First tab (Patient Profile) should be active by default
      expect(
        find.textContaining('patient profile update payload'),
        findsOneWidget,
      );
    });

    testWidgets('should switch to appointment tab', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Tap on Appointment tab
      await tester.tap(find.text('Appointment'));
      await tester.pumpAndSettle();

      // Should show appointment tab content
      expect(
        find.textContaining('appointment request payload'),
        findsOneWidget,
      );
    });

    testWidgets('should switch to record tab', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Tap on Record tab
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();

      // Should show record tab content
      expect(find.textContaining('uploaded record payload'), findsOneWidget);
    });

    testWidgets('should switch to vitals tab', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Tap on Vitals tab
      await tester.tap(find.text('Vitals'));
      await tester.pumpAndSettle();

      // Should show vitals tab content
      expect(find.textContaining('patient vitals payload'), findsOneWidget);
    });

    testWidgets('should switch to reminder tab', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Tap on Reminder tab
      await tester.tap(find.text('Reminder'));
      await tester.pumpAndSettle();

      // Should show reminder tab content
      expect(find.textContaining('reminder event payload'), findsOneWidget);
    });

    testWidgets('should have JSON editor in each tab', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // First tab should have editor
      expect(find.byType(TextField), findsOneWidget);

      // Tab bar should exist and be visible
      expect(find.byType(TabBar), findsOneWidget);
    });

    testWidgets('should have form builder and submit buttons', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Should have at least 2 buttons: Form Builder and Submit
      final buttonFinders = find.byType(ElevatedButton);
      expect(buttonFinders, findsWidgets);
      // At least 2 per tab (Form Builder and Submit)
      expect(find.byIcon(Icons.edit), findsOneWidget);
      expect(find.byIcon(Icons.upload), findsOneWidget);
    });

    testWidgets('should accept JSON text input', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Find the text field
      final textField = find.byType(TextField).first;
      expect(textField, findsOneWidget);

      // Enter some JSON text
      await tester.enterText(textField, '{"test": "data"}');
      await tester.pumpAndSettle();

      // Verify text was entered
      expect(find.text('{"test": "data"}'), findsOneWidget);
    });

    testWidgets('should load sample payload when form builder is clicked', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Click form builder button in first tab
      final formBuilderBtn = find.byIcon(Icons.edit).first;
      await tester.tap(formBuilderBtn);
      await tester.pumpAndSettle();

      // Sample patient profile should be loaded in text field
      final payloadField = tester.widget<TextField>(find.byType(TextField).first);
      expect(payloadField.controller?.text, contains('externalPatientId'));
    });

    testWidgets('should display tab switching correctly', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Start in Patient Profile tab
      expect(find.text('Patient Profile Update JSON'), findsOneWidget);

      // Switch to Appointment
      await tester.tap(find.text('Appointment'));
      await tester.pumpAndSettle();
      expect(find.text('Appointment Request JSON'), findsOneWidget);

      // Switch to Record
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(find.text('Uploaded Record JSON'), findsOneWidget);

      // Switch back to Patient Profile
      await tester.tap(find.text('Patient Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Patient Profile Update JSON'), findsOneWidget);
    });

    testWidgets('should render scroll view for long content', (
      WidgetTester tester,
    ) async {
      // Set a small window to force scrolling
      tester.view.physicalSize = const Size(400, 600);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(home: LocalIntegrationSimulatorScreen()),
      );

      // Should have single child scroll view
      expect(find.byType(SingleChildScrollView), findsWidgets);

      // Can scroll to see more content
      await tester.dragFrom(const Offset(200, 300), const Offset(200, -300));
      await tester.pumpAndSettle();

      // Content is still visible
      expect(find.byType(TabBarView), findsOneWidget);
    });
  });
}
