import 'package:clinic_emr/screens/add_visit_screen.dart';
import 'package:clinic_emr/providers/prescription_language_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Add Visit screen loads UI', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => PrescriptionLanguageProvider(),
        child: const MaterialApp(home: AddVisitScreen(patientId: '1')),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('New Visit'), findsOneWidget);
    expect(find.text('Prescription'), findsOneWidget);

    await tester.tap(find.text('Prescription'));
    await tester.pumpAndSettle();

    expect(find.text('Add Medicine'), findsOneWidget);
  });
}
