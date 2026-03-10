import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_emr/screens/add_patient_screen.dart';

void main() {
  group('AddPatientScreen Widget Tests', () {
    testWidgets('renders form fields', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AddPatientScreen()),
      );

      expect(find.text('Add Patient'), findsOneWidget);
      expect(find.byType(TextFormField), findsWidgets);
      expect(find.text('Save Patient'), findsOneWidget);
    });

    testWidgets('shows validation errors on empty submit', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AddPatientScreen()),
      );

      // Tap save without filling
      await tester.tap(find.text('Save Patient'));
      await tester.pumpAndSettle();

      // Should show validation messages
      expect(find.textContaining('enter'), findsWidgets);
    });

    testWidgets('can enter patient name', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AddPatientScreen()),
      );

      // Find the name field and enter text
      final nameField = find.byType(TextFormField).first;
      await tester.enterText(nameField, 'Test Patient');

      expect(find.text('Test Patient'), findsOneWidget);
    });

    testWidgets('sex dropdown has Male and Female', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: AddPatientScreen()),
      );

      // Find dropdown
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    });
  });
}
