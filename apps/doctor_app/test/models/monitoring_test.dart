import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/blood_glucose_log.dart';
import 'package:clinic_domain/models/bmi_log.dart';
import 'package:clinic_domain/models/insulin_log.dart';
import 'package:clinic_domain/models/health_reminder.dart';
import 'package:clinic_ui_widgets/utils/health_monitoring_rules.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // ── Model Serialization Tests ──
  group('PatientVital model', () {
    test('toMap and fromMap round-trip', () {
      final v = PatientVital(
        patientId: '1', vitalType: 'blood_pressure', value: 140, value2: 90,
        unit: 'mmHg', recordedAt: '2026-03-12', reviewStatus: 'unreviewed',
      );
      final map = v.toMap();
      expect(map['vital_type'], 'blood_pressure');
      expect(map['value'], 140);
      expect(map['value2'], 90);

      final restored = PatientVital.fromMap(map);
      expect(restored.vitalType, 'blood_pressure');
      expect(restored.value, 140);
      expect(restored.value2, 90);
    });
  });

  group('BloodGlucoseLog model', () {
    test('toMap and fromMap round-trip', () {
      final g = BloodGlucoseLog(
        patientId: '1', glucoseType: 'fasting', value: 130,
        recordedAt: '2026-03-12', reviewStatus: 'unreviewed',
      );
      final map = g.toMap();
      expect(map['glucose_type'], 'fasting');
      expect(map['value'], 130);

      final restored = BloodGlucoseLog.fromMap(map);
      expect(restored.glucoseType, 'fasting');
      expect(restored.value, 130);
    });
  });

  group('BmiLog model', () {
    test('computeBmi returns correct value', () {
      expect(BmiLog.computeBmi(70, 170), closeTo(24.2, 0.1));
      expect(BmiLog.computeBmi(50, 160), closeTo(19.5, 0.1));
      expect(BmiLog.computeBmi(100, 0), 0); // edge case
    });

    test('toMap and fromMap round-trip', () {
      final b = BmiLog(
        patientId: '1', weight: 70, height: 170, bmi: 24.2,
        recordedAt: '2026-03-12',
      );
      final restored = BmiLog.fromMap(b.toMap());
      expect(restored.weight, 70);
      expect(restored.bmi, 24.2);
    });
  });

  group('InsulinLog model', () {
    test('toMap and fromMap round-trip', () {
      final i = InsulinLog(
        patientId: '1', insulinType: 'basal', dose: 10.5,
        brandName: 'Lantus', recordedAt: '2026-03-12',
      );
      final restored = InsulinLog.fromMap(i.toMap());
      expect(restored.insulinType, 'basal');
      expect(restored.dose, 10.5);
      expect(restored.brandName, 'Lantus');
    });
  });

  group('HealthReminder model', () {
    test('toMap and fromMap round-trip', () {
      final r = HealthReminder(
        patientId: '1', reminderType: 'medication',
        title: 'Take Metformin', scheduledAt: '2026-03-12T08:00:00',
      );
      final restored = HealthReminder.fromMap(r.toMap());
      expect(restored.reminderType, 'medication');
      expect(restored.title, 'Take Metformin');
      expect(restored.status, 'pending');
    });
  });

  // ── Threshold Rule Tests ──
  group('HealthMonitoringRules', () {
    test('BP flagging', () {
      expect(HealthMonitoringRules.flagVital('blood_pressure', 150, value2: 95), contains('SYS HIGH'));
      expect(HealthMonitoringRules.flagVital('blood_pressure', 120, value2: 80), isNull);
      expect(HealthMonitoringRules.flagVital('blood_pressure', 85, value2: 55), contains('SYS LOW'));
    });

    test('Pulse flagging', () {
      expect(HealthMonitoringRules.flagVital('pulse', 110), 'HIGH');
      expect(HealthMonitoringRules.flagVital('pulse', 50), 'LOW');
      expect(HealthMonitoringRules.flagVital('pulse', 72), isNull);
    });

    test('Temperature flagging', () {
      expect(HealthMonitoringRules.flagVital('temperature', 39.0), 'FEVER');
      expect(HealthMonitoringRules.flagVital('temperature', 34.0), 'HYPOTHERMIA');
      expect(HealthMonitoringRules.flagVital('temperature', 36.5), isNull);
    });

    test('SPO2 flagging', () {
      expect(HealthMonitoringRules.flagVital('spo2', 92), 'LOW');
      expect(HealthMonitoringRules.flagVital('spo2', 98), isNull);
    });

    test('Glucose flagging', () {
      expect(HealthMonitoringRules.flagGlucose('fasting', 130), 'HIGH');
      expect(HealthMonitoringRules.flagGlucose('fasting', 65), 'LOW');
      expect(HealthMonitoringRules.flagGlucose('fasting', 100), isNull);
      expect(HealthMonitoringRules.flagGlucose('postprandial', 200), 'HIGH');
      expect(HealthMonitoringRules.flagGlucose('random', 250), 'HIGH');
    });

    test('BMI flagging', () {
      expect(HealthMonitoringRules.flagBmi(17), 'UNDERWEIGHT');
      expect(HealthMonitoringRules.flagBmi(22), isNull);
      expect(HealthMonitoringRules.flagBmi(27), 'OVERWEIGHT');
      expect(HealthMonitoringRules.flagBmi(35), 'OBESE');
    });
  });

  // ── DB CRUD Tests ──
  group('V17 Monitoring DB CRUD', () {
    late Database db;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE patient_vitals (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER NOT NULL,
                vital_type TEXT NOT NULL,
                value REAL NOT NULL,
                value2 REAL,
                unit TEXT NOT NULL,
                source_type TEXT DEFAULT 'doctor_app',
                recorded_at TEXT NOT NULL,
                entered_by TEXT DEFAULT 'doctor',
                review_status TEXT DEFAULT 'unreviewed',
                notes TEXT,
                is_deleted INTEGER DEFAULT 0
              )
            ''');
            await db.execute('''
              CREATE TABLE blood_glucose_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER NOT NULL,
                glucose_type TEXT NOT NULL,
                value REAL NOT NULL,
                source_type TEXT DEFAULT 'doctor_app',
                recorded_at TEXT NOT NULL,
                entered_by TEXT DEFAULT 'doctor',
                review_status TEXT DEFAULT 'unreviewed',
                notes TEXT,
                is_deleted INTEGER DEFAULT 0
              )
            ''');
            await db.execute('''
              CREATE TABLE insulin_logs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER NOT NULL,
                insulin_type TEXT NOT NULL,
                dose REAL NOT NULL,
                brand_name TEXT,
                source_type TEXT DEFAULT 'doctor_app',
                recorded_at TEXT NOT NULL,
                entered_by TEXT DEFAULT 'doctor',
                review_status TEXT DEFAULT 'unreviewed',
                notes TEXT,
                is_deleted INTEGER DEFAULT 0
              )
            ''');
          },
        ),
      );
    });

    tearDown(() async { await db.close(); });

    test('patient_vitals CRUD', () async {
      final id = await db.insert('patient_vitals', {
        'patient_id': 1, 'vital_type': 'blood_pressure',
        'value': 150, 'value2': 95, 'unit': 'mmHg', 'recorded_at': '2026-03-12',
      });
      expect(id, greaterThan(0));

      final rows = await db.query('patient_vitals', where: 'id = ?', whereArgs: [id]);
      expect(rows.first['value'], 150);
      expect(rows.first['review_status'], 'unreviewed');

      await db.update('patient_vitals', {'review_status': 'reviewed'}, where: 'id = ?', whereArgs: [id]);
      final updated = await db.query('patient_vitals', where: 'id = ?', whereArgs: [id]);
      expect(updated.first['review_status'], 'reviewed');
    });

    test('blood_glucose_logs CRUD', () async {
      final id = await db.insert('blood_glucose_logs', {
        'patient_id': 1, 'glucose_type': 'fasting', 'value': 145,
        'source_type': 'patient_app', 'recorded_at': '2026-03-12',
      });
      expect(id, greaterThan(0));

      final rows = await db.query('blood_glucose_logs', where: 'id = ?', whereArgs: [id]);
      expect(rows.first['glucose_type'], 'fasting');
      expect(rows.first['value'], 145);
    });

    test('insulin_logs CRUD', () async {
      final id = await db.insert('insulin_logs', {
        'patient_id': 1, 'insulin_type': 'basal', 'dose': 10.5,
        'brand_name': 'Lantus', 'recorded_at': '2026-03-12',
      });
      expect(id, greaterThan(0));

      final rows = await db.query('insulin_logs', where: 'id = ?', whereArgs: [id]);
      expect(rows.first['insulin_type'], 'basal');
      expect(rows.first['dose'], 10.5);
      expect(rows.first['brand_name'], 'Lantus');
    });
  });
}

