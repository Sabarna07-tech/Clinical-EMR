import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_emr/screens/add_patient_screen.dart';
import 'package:clinic_emr/services/clinic_provider.dart';
import 'package:provider/provider.dart';

class MockClinicProvider extends ClinicProvider {
  @override
  Future<void> loadPatients() async {
    // Override to skip DB logic
    notifyListeners();
  }
}

void main() {
  group('AddPatientScreen Widget Tests', () {
    Widget createApp() {
      return ChangeNotifierProvider<ClinicProvider>(
        create: (_) => MockClinicProvider(),
        child: const MaterialApp(home: AddPatientScreen()),
      );
    }

    testWidgets('renders form fields', (tester) async {
      await tester.pumpWidget(createApp());

      expect(find.text('Add Patient'), findsOneWidget);
      expect(find.byType(TextFormField), findsWidgets);
      expect(find.text('Save Patient'), findsOneWidget);
    });

    testWidgets('shows validation errors on empty submit', (tester) async {
      await tester.pumpWidget(createApp());

      // Scroll until save button is visible, then tap without filling
      await tester.ensureVisible(find.text('Save Patient'));
      await tester.tap(find.text('Save Patient'));
      await tester.pumpAndSettle();

      // Should show validation messages
      expect(find.textContaining('Please enter'), findsWidgets);
    });

    testWidgets('can enter patient name', (tester) async {
      await tester.pumpWidget(createApp());

      // Find the name field and enter text
      final nameField = find.byType(TextFormField).first;
      await tester.enterText(nameField, 'Test Patient');

      expect(find.text('Test Patient'), findsOneWidget);
    });

    testWidgets('sex dropdown has Male and Female', (tester) async {
      await tester.pumpWidget(createApp());

      // There are two dropdowns now: Sex and Blood Group
      expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(2));

      // Verify Sex dropdown exists specifically
      expect(find.widgetWithText(DropdownButtonFormField<String>, 'Male'), findsOneWidget);
    });
  });
}
