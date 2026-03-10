import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:io';
import 'package:clinic_emr/services/database_helper.dart';

void main() {
  group('Database Migration Logic', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    test('Test JSON Export format is successfully generated', () async {
      // 1. Export JSON
      final data = await DatabaseHelper.instance.exportDatabaseJson();
      
      // 2. Validate Root Keys
      expect(data.containsKey('patients'), isTrue);
      expect(data.containsKey('visits'), isTrue);
      expect(data.containsKey('medicines'), isTrue);
      expect(data.containsKey('reports'), isTrue);
      
      // 3. Validate Types
      expect(data['patients'], isA<List>());
      expect(data['visits'], isA<List>());
      expect(data['medicines'], isA<List>());
      expect(data['reports'], isA<List>());
    });
  });
}
