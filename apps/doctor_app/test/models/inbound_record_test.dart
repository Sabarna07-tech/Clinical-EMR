import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_domain/models/inbound_record.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('InboundRecord Model', () {
    test('toMap and fromMap round-trip with default fields', () {
      final now = DateTime.now().toIso8601String();
      final record = InboundRecord(
        sourceType: 'patient_app',
        title: 'Basic Record',
        createdAt: now,
        updatedAt: now,
      );

      final map = record.toMap();
      expect(map['title'], 'Basic Record');
      expect(map['category'], 'other');
      expect(map['review_status'], 'pending');
      expect(map['source_type'], 'patient_app');
      expect(map['payload_json'], '{}');

      final restored = InboundRecord.fromMap(map);
      expect(restored.title, 'Basic Record');
      expect(restored.category, 'other');
      expect(restored.reviewStatus, 'pending');
      expect(restored.sourceType, 'patient_app');
    });

    test('toMap and fromMap round-trip with all Phase 25 fields', () {
      final now = DateTime.now().toIso8601String();
      final record = InboundRecord(
        id: '1',
        patientId: '42',
        sourceType: 'patient_app',
        title: 'Blood Test Results',
        category: 'lab_test',
        filePath: '/path/to/doc.pdf',
        reportDate: '2026-03-01',
        extractedSummary: 'Normal hemoglobin levels.',
        tags: 'routine, blood',
        reviewStatus: 'linked',
        reviewedBy: 'doctor',
        createdAt: now,
        updatedAt: now,
      );

      final map = record.toMap();
      expect(map['title'], 'Blood Test Results');
      expect(map['category'], 'lab_test');
      expect(map['file_path'], '/path/to/doc.pdf');
      expect(map['report_date'], '2026-03-01');
      expect(map['extracted_summary'], 'Normal hemoglobin levels.');
      expect(map['tags'], 'routine, blood');

      final restored = InboundRecord.fromMap(map);
      expect(restored.title, 'Blood Test Results');
      expect(restored.category, 'lab_test');
      expect(restored.filePath, '/path/to/doc.pdf');
      expect(restored.reportDate, '2026-03-01');
      expect(restored.extractedSummary, 'Normal hemoglobin levels.');
      expect(restored.reviewStatus, 'linked');
    });

    test('copyWith creates correct copy', () {
      final now = DateTime.now().toIso8601String();
      final original = InboundRecord(
        id: '1',
        sourceType: 'patient_app',
        title: 'Old Title',
        category: 'other',
        createdAt: now,
        updatedAt: now,
      );

      final updated = original.copyWith(
        title: 'New Title',
        category: 'scan',
        reviewStatus: 'rejected',
        patientId: '99',
      );

      expect(updated.id, '1');
      expect(updated.title, 'New Title');
      expect(updated.category, 'scan');
      expect(updated.reviewStatus, 'rejected');
      expect(updated.patientId, '99');
      expect(updated.sourceType, 'patient_app');
    });
  });

  group('V16 DB Migration (Inbound Records)', () {
    late Database db;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            // Create legacy inbound_records table (pre-V16)
            await db.execute('''
              CREATE TABLE inbound_records (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER,
                external_reference TEXT,
                payload_json TEXT NOT NULL,
                source_type TEXT NOT NULL,
                review_status TEXT DEFAULT 'pending',
                reviewed_by TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL,
                is_deleted INTEGER DEFAULT 0,
                category TEXT DEFAULT 'other',
                title TEXT DEFAULT 'Untitled Record',
                file_path TEXT,
                report_date TEXT,
                extracted_summary TEXT,
                tags TEXT
              )
            ''');
          },
        ),
      );
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'inbound_records table supports new Phase 25 columns and CRUD',
      () async {
        final now = DateTime.now().toIso8601String();

        // CREATE
        final id = await db.insert('inbound_records', {
          'source_type': 'patient_app',
          'payload_json': '{}',
          'title': 'Test MRI Scan',
          'category': 'scan',
          'file_path': 'import:123',
          'extracted_summary': 'No anomalies detected.',
          'created_at': now,
          'updated_at': now,
        });

        expect(id, greaterThan(0));

        // READ
        final rows = await db.query(
          'inbound_records',
          where: 'id = ?',
          whereArgs: [id],
        );
        expect(rows.length, 1);
        expect(rows.first['title'], 'Test MRI Scan');
        expect(rows.first['category'], 'scan');
        expect(rows.first['file_path'], 'import:123');
        expect(rows.first['extracted_summary'], 'No anomalies detected.');
        expect(rows.first['review_status'], 'pending');

        // UPDATE
        await db.update(
          'inbound_records',
          {'review_status': 'linked', 'patient_id': 42},
          where: 'id = ?',
          whereArgs: [id],
        );

        final updated = await db.query(
          'inbound_records',
          where: 'id = ?',
          whereArgs: [id],
        );
        expect(updated.first['review_status'], 'linked');
        expect(updated.first['patient_id'], 42);

        // DELETE (Soft delete)
        await db.update(
          'inbound_records',
          {'is_deleted': 1},
          where: 'id = ?',
          whereArgs: [id],
        );

        final deleted = await db.query(
          'inbound_records',
          where: 'id = ?',
          whereArgs: [id],
        );
        expect(deleted.first['is_deleted'], 1);
      },
    );
  });
}
