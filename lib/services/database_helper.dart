import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/patient.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../models/report.dart';
import '../models/medicine_master.dart';
import '../models/investigation_master.dart';
import '../models/advice_master.dart';
import '../models/diagnosis_template.dart';
import '../models/prescription_template.dart';
import '../models/appointment.dart';
import '../utils/master_data_seeder.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('clinic_emr.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 6, // Incremented for Phase 10 Appointments
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE visits ADD COLUMN advice TEXT DEFAULT ""');
      await db.execute('ALTER TABLE visits ADD COLUMN investigation TEXT DEFAULT ""');
    }
    if (oldVersion < 4) {
      await _createMasterTables(db);
      await _seedMasterData(db);
    }
    if (oldVersion < 5) {
      await db.execute('ALTER TABLE patients ADD COLUMN allergies TEXT DEFAULT ""');
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE appointments (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          patient_id INTEGER NOT NULL,
          appointment_date TEXT NOT NULL,
          appointment_time TEXT NOT NULL,
          status TEXT NOT NULL,
          reason TEXT,
          notes TEXT,
          follow_up_from_visit_id INTEGER,
          FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
        )
      ''');
    }
  }

  Future _createMasterTables(Database db) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const integerType = 'INTEGER NOT NULL';

    await db.execute('''
      CREATE TABLE medicine_master (
        id $idType,
        brand_name $textType,
        generic_name $textType,
        strength $textType,
        form $textType,
        common_frequency $textType,
        common_duration $textType,
        notes $textType,
        search_keywords $textType
      )
    ''');
    await db.execute('''
      CREATE TABLE investigation_master (
        id $idType,
        name $textType,
        category $textType
      )
    ''');
    await db.execute('''
      CREATE TABLE advice_master (
        id $idType,
        advice_text $textType,
        category $textType
      )
    ''');
    await db.execute('''
      CREATE TABLE diagnosis_template (
        id $idType,
        diagnosis_name $textType,
        default_advice $textType,
        default_investigation $textType
      )
    ''');
    await db.execute('''
      CREATE TABLE prescription_template (
        id $idType,
        diagnosis_template_id $integerType,
        medicine_master_id $integerType,
        dosage $textType,
        frequency $textType,
        duration $textType,
        instructions $textType,
        FOREIGN KEY (diagnosis_template_id) REFERENCES diagnosis_template (id) ON DELETE CASCADE,
        FOREIGN KEY (medicine_master_id) REFERENCES medicine_master (id) ON DELETE CASCADE
      )
    ''');
  }

  Future _seedMasterData(Database db) async {
    final batch = db.batch();
    for (var med in MasterDataSeeder.medicines) {
      batch.insert('medicine_master', med.toMap());
    }
    for (var inv in MasterDataSeeder.investigations) {
      batch.insert('investigation_master', inv.toMap());
    }
    for (var adv in MasterDataSeeder.adviceLines) {
      batch.insert('advice_master', adv.toMap());
    }
    for (var dt in MasterDataSeeder.diagnosisTemplates) {
      batch.insert('diagnosis_template', dt.toMap());
    }
    for (var pt in MasterDataSeeder.prescriptionTemplates) {
      batch.insert('prescription_template', pt.toMap());
    }
    await batch.commit(noResult: true);
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const integerType = 'INTEGER NOT NULL';

    await db.execute('''
      CREATE TABLE patients (
        patient_id $idType,
        name $textType,
        age $integerType,
        sex $textType,
        phone $textType,
        address $textType,
        created_at $textType,
        allergies TEXT DEFAULT ""
      )
    ''');

    await db.execute('''
      CREATE TABLE visits (
        visit_id $idType,
        patient_id $integerType,
        date $textType,
        symptoms $textType,
        diagnosis $textType,
        notes TEXT,
        advice TEXT,
        investigation TEXT,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE medicines (
        medicine_id $idType,
        visit_id $integerType,
        medicine_name $textType,
        dosage $textType,
        frequency $textType,
        duration $textType,
        instructions TEXT,
        FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE reports (
        report_id $idType,
        visit_id $integerType,
        file_path $textType,
        report_type $textType,
        date $textType,
        FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE appointments (
        id $idType,
        patient_id $integerType,
        appointment_date $textType,
        appointment_time $textType,
        status $textType,
        reason TEXT,
        notes TEXT,
        follow_up_from_visit_id INTEGER,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await _createMasterTables(db);
    await _seedMasterData(db);
  }

  // Patients CRUD
  Future<int> insertPatient(Patient patient) async {
    final db = await instance.database;
    return await db.insert('patients', patient.toMap());
  }

  Future<List<Patient>> getAllPatients() async {
    final db = await instance.database;
    final result = await db.query('patients', orderBy: 'name ASC');
    return result.map((map) => Patient.fromMap(map)).toList();
  }

  Future<int> updatePatient(Patient patient) async {
    final db = await instance.database;
    return db.update(
      'patients',
      patient.toMap(),
      where: 'patient_id = ?',
      whereArgs: [patient.patientId],
    );
  }

  Future<List<Patient>> searchPatients(String query) async {
    final db = await instance.database;
    final result = await db.query(
      'patients',
      where: 'name LIKE ? OR phone LIKE ?',
      whereArgs: ['%$query%', '%$query%'],
      orderBy: 'name ASC',
    );
    return result.map((map) => Patient.fromMap(map)).toList();
  }

  // Visits CRUD
  Future<int> insertVisit(Visit visit) async {
    final db = await instance.database;
    return await db.insert('visits', visit.toMap());
  }

  Future<List<Visit>> getVisitsForPatient(int patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'visits',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      orderBy: 'date DESC',
    );
    return result.map((map) => Visit.fromMap(map)).toList();
  }

  // Medicines CRUD
  Future<int> insertMedicine(Medicine medicine) async {
    final db = await instance.database;
    return await db.insert('medicines', medicine.toMap());
  }

  Future<List<Medicine>> getMedicinesForVisit(int visitId) async {
    final db = await instance.database;
    final result = await db.query(
      'medicines',
      where: 'visit_id = ?',
      whereArgs: [visitId],
    );
    return result.map((map) => Medicine.fromMap(map)).toList();
  }

  // Reports CRUD
  Future<int> insertReport(Report report) async {
    final db = await instance.database;
    return await db.insert('reports', report.toMap());
  }

  Future<List<Report>> getReportsForVisit(int visitId) async {
    final db = await instance.database;
    final result = await db.query(
      'reports',
      where: 'visit_id = ?',
      whereArgs: [visitId],
    );
    return result.map((map) => Report.fromMap(map)).toList();
  }

  // Master Data CRUD
  Future<List<MedicineMaster>> searchMedicineMaster(String query) async {
    final db = await instance.database;
    final String searchParam = '%$query%';
    final result = await db.query(
      'medicine_master',
      where: 'brand_name LIKE ? OR generic_name LIKE ? OR search_keywords LIKE ?',
      whereArgs: [searchParam, searchParam, searchParam],
      orderBy: 'brand_name ASC',
      limit: 20,
    );
    return result.map((map) => MedicineMaster.fromMap(map)).toList();
  }

  Future<MedicineMaster?> getMedicineMasterById(int id) async {
    final db = await instance.database;
    final result = await db.query(
      'medicine_master',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (result.isNotEmpty) {
      return MedicineMaster.fromMap(result.first);
    }
    return null;
  }

  Future<List<InvestigationMaster>> getAllInvestigations() async {
    final db = await instance.database;
    final result = await db.query('investigation_master', orderBy: 'name ASC');
    return result.map((map) => InvestigationMaster.fromMap(map)).toList();
  }

  Future<List<AdviceMaster>> getAllAdvice() async {
    final db = await instance.database;
    final result = await db.query('advice_master', orderBy: 'advice_text ASC');
    return result.map((map) => AdviceMaster.fromMap(map)).toList();
  }

  Future<List<DiagnosisTemplate>> getAllDiagnosisTemplates() async {
    final db = await instance.database;
    final result = await db.query('diagnosis_template', orderBy: 'diagnosis_name ASC');
    return result.map((map) => DiagnosisTemplate.fromMap(map)).toList();
  }

  Future<List<PrescriptionTemplate>> getPrescriptionTemplates(int diagnosisTemplateId) async {
    final db = await instance.database;
    final result = await db.query(
      'prescription_template',
      where: 'diagnosis_template_id = ?',
      whereArgs: [diagnosisTemplateId],
    );
    return result.map((map) => PrescriptionTemplate.fromMap(map)).toList();
  }

  Future<int> insertDiagnosisTemplate(DiagnosisTemplate template) async {
    final db = await instance.database;
    return await db.insert('diagnosis_template', template.toMap());
  }

  // Appointments CRUD
  Future<int> insertAppointment(Appointment appointment) async {
    final db = await instance.database;
    return await db.insert('appointments', appointment.toMap());
  }

  Future<int> updateAppointment(Appointment appointment) async {
    final db = await instance.database;
    return await db.update(
      'appointments',
      appointment.toMap(),
      where: 'id = ?',
      whereArgs: [appointment.id],
    );
  }

  Future<List<Appointment>> getAppointmentsByDate(String date) async {
    final db = await instance.database;
    final result = await db.query(
      'appointments',
      where: 'appointment_date = ?',
      whereArgs: [date],
      orderBy: 'appointment_time ASC',
    );
    return result.map((map) => Appointment.fromMap(map)).toList();
  }

  Future<List<Appointment>> getAppointmentsForPatient(int patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'appointments',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      orderBy: 'appointment_date DESC, appointment_time DESC',
    );
    return result.map((map) => Appointment.fromMap(map)).toList();
  }
  
  Future<List<Appointment>> searchAppointmentsByPatientNameOrPhone(String query, String date) async {
    // Requires a JOIN with the patients table
    final db = await instance.database;
    final String searchParam = '%$query%';
    final result = await db.rawQuery('''
      SELECT a.* FROM appointments a
      INNER JOIN patients p ON a.patient_id = p.patient_id
      WHERE a.appointment_date = ? AND (p.name LIKE ? OR p.phone LIKE ?)
      ORDER BY a.appointment_time ASC
    ''', [date, searchParam, searchParam]);
    return result.map((map) => Appointment.fromMap(map)).toList();
  }

  // Backup / Export function
  Future<Map<String, dynamic>> exportDatabaseJson() async {
    final db = await instance.database;
    return {
      'patients': await db.query('patients'),
      'visits': await db.query('visits'),
      'medicines': await db.query('medicines'),
      'reports': await db.query('reports'),
    };
  }
}
