import 'package:clinic_domain/models/staff.dart';
import 'package:clinic_emr/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_emr/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ClinicApp boots to welcome screen when unauthenticated', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ClinicApp(
        isPinSet: true,
        initialLanguage: 'en',
        initialThemeMode: ThemeMode.light,
        loadInitialPatients: false,
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('PulseDesk'), findsOneWidget);
    expect(find.text('I am a Doctor'), findsOneWidget);
    expect(find.text('I am Clinic Staff'), findsOneWidget);
  });

  testWidgets('Welcome screen routes clinic staff to staff login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ClinicApp(
        isPinSet: true,
        initialLanguage: 'en',
        initialThemeMode: ThemeMode.light,
        loadInitialPatients: false,
      ),
    );

    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue as Staff'));
    await tester.tap(find.text('Continue as Staff'));
    await tester.pumpAndSettle();

    expect(find.text('Staff Login'), findsOneWidget);
    expect(find.text('Phone Number'), findsOneWidget);
  });

  testWidgets(
    'Welcome screen doctor path opens doctor login and register clinic actions',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ClinicApp(
          isPinSet: true,
          initialLanguage: 'en',
          initialThemeMode: ThemeMode.light,
          loadInitialPatients: false,
        ),
      );

      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue as Doctor'));
      await tester.tap(find.text('Continue as Doctor'));
      await tester.pumpAndSettle();

      expect(find.text('Login'), findsOneWidget);
      expect(find.text('Register Clinic'), findsOneWidget);

      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('Doctor Login'), findsOneWidget);
      expect(find.text('Phone Number'), findsOneWidget);
    },
  );

  testWidgets(
    'Welcome screen doctor path can navigate to clinic registration',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ClinicApp(
          isPinSet: true,
          initialLanguage: 'en',
          initialThemeMode: ThemeMode.light,
          loadInitialPatients: false,
        ),
      );

      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue as Doctor'));
      await tester.tap(find.text('Continue as Doctor'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Register Clinic'));
      await tester.pumpAndSettle();

      expect(find.text('Clinic Setup'), findsOneWidget);
      expect(find.text('Save and Continue'), findsOneWidget);
    },
  );

  testWidgets(
    'ClinicApp boots to pin setup when authenticated and no PIN exists',
    (WidgetTester tester) async {
      final authProvider = AuthProvider(
        initialUser: ClinicStaff(
          id: '42',
          name: 'Dr. Test User',
          role: 'Doctor',
          phone: '+91 9999999999',
          email: 'doctor@example.com',
          permissions: const StaffPermissions(),
        ),
      );

      await tester.pumpWidget(
        ClinicApp(
          isPinSet: false,
          initialLanguage: 'en',
          initialThemeMode: ThemeMode.light,
          authProvider: authProvider,
          loadInitialPatients: false,
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Set Your App PIN'), findsOneWidget);
    },
  );
}
