import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/patient.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../models/report.dart';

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
      version: 3, // Incremented for Clinic Profile fields
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE visits ADD COLUMN advice TEXT DEFAULT ""');
      await db.execute('ALTER TABLE visits ADD COLUMN investigation TEXT DEFAULT ""');
    }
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
        created_at $textType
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
