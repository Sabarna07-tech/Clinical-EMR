import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_emr/screens/doctor_onboarding_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('DoctorOnboardingScreen renders required fields', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: DoctorOnboardingScreen(),
    ));

    // Doctor profile inputs
    expect(find.text('Doctor Details'), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
    expect(find.text('Full Name (e.g. Dr. Jane Doe)'), findsOneWidget);
    expect(find.text('Qualifications (e.g. MBBS, MD)'), findsOneWidget);
    expect(find.text('Registration Number'), findsOneWidget);

    // Clinic profile inputs
    expect(find.text('Clinic Details'), findsOneWidget);
    expect(find.text('Clinic Name'), findsOneWidget);
    expect(find.text('Clinic Address'), findsOneWidget);

    // Specialization Dropdown
    expect(find.text('General Medicine'), findsOneWidget); // Default value
    
    // Save button
    expect(find.text('Save and Continue'), findsOneWidget);
  });

  testWidgets('DoctorOnboardingScreen shows validation errors for empty fields', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: DoctorOnboardingScreen(),
    ));

    // Tap save without filling
    await tester.ensureVisible(find.text('Save and Continue'));
    await tester.tap(find.text('Save and Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter your name'), findsOneWidget);
    expect(find.text('Please enter your qualifications'), findsOneWidget);
    expect(find.text('Please enter your registration number'), findsOneWidget);
    expect(find.text('Please enter clinic name'), findsOneWidget);
  });
}
