import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:clinic_emr/screens/home_screen.dart';
import 'package:clinic_emr/services/clinic_provider.dart';

void main() {
  group('HomeScreen Widget Tests', () {
    Widget createApp() {
      return ChangeNotifierProvider(
        create: (_) => ClinicProvider(),
        child: const MaterialApp(home: HomeScreen()),
      );
    }

    testWidgets('renders bottom navigation bar with 4 tabs', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      expect(find.byType(BottomNavigationBar), findsOneWidget);
      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('Appointments'), findsOneWidget);
      expect(find.text('Billing'), findsOneWidget);
      expect(find.text('Analytics'), findsOneWidget);
    });

    testWidgets('renders app bar with title', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      expect(find.text('Clinic Dashboard'), findsOneWidget);
    });

    testWidgets('FAB shows on patients tab', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('search field is present', (tester) async {
      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
    });
  });
}
