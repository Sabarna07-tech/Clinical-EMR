import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:clinic_emr/screens/home_screen.dart';
import 'package:clinic_emr/services/clinic_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class MockClinicProvider extends ClinicProvider {
  @override
  Future<void> loadPatients() async {
    // Skip DB
    notifyListeners();
  }
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dbPath = join(await getDatabasesPath(), 'clinic_emr.db');
    await databaseFactory.deleteDatabase(dbPath);
  });

  group('HomeScreen Widget Tests', () {
    Widget createApp() {
      return ChangeNotifierProvider<ClinicProvider>(
        create: (_) => MockClinicProvider(),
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
