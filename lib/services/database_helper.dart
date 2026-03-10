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
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../models/payment.dart';
import '../models/audit_log.dart';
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
      version: 10, // Incremented for Phase 15 Multi-Tenant Prep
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
    if (oldVersion < 7) {
      await _createBillingTables(db);
    }
    if (oldVersion < 8) {
      // Recreate reports table with nullable visit_id and new columns
      await db.execute('ALTER TABLE reports RENAME TO reports_old');
      await db.execute('''
        CREATE TABLE reports (
          report_id INTEGER PRIMARY KEY AUTOINCREMENT,
          patient_id INTEGER NOT NULL DEFAULT 0,
          visit_id INTEGER,
          file_path TEXT NOT NULL,
          report_type TEXT NOT NULL,
          date TEXT NOT NULL,
          category TEXT DEFAULT 'other',
          notes TEXT DEFAULT '',
          FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE,
          FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE SET NULL
        )
      ''');
      // Migrate old data, inferring patient_id from the visit
      await db.execute('''
        INSERT INTO reports (report_id, patient_id, visit_id, file_path, report_type, date, category, notes)
        SELECT r.report_id, COALESCE(v.patient_id, 0), r.visit_id, r.file_path, r.report_type, r.date, 'other', ''
        FROM reports_old r
        LEFT JOIN visits v ON r.visit_id = v.visit_id
      ''');
      await db.execute('DROP TABLE reports_old');
    }
    if (oldVersion < 9) {
      // Add soft delete + timestamps to all major tables
      final tables = ['patients', 'visits', 'medicines', 'reports', 'invoices', 'appointments'];
      for (var table in tables) {
        try { await db.execute('ALTER TABLE $table ADD COLUMN is_deleted INTEGER DEFAULT 0'); } catch (_) {}
        try { await db.execute('ALTER TABLE $table ADD COLUMN deleted_at TEXT'); } catch (_) {}
        try { await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT'); } catch (_) {}
      }
      // Create audit_log table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS audit_log (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          entity_type TEXT NOT NULL,
          entity_id INTEGER NOT NULL,
          action TEXT NOT NULL,
          timestamp TEXT NOT NULL,
          summary TEXT DEFAULT ''
        )
      ''');
    }
    if (oldVersion < 10) {
      await _createMultiTenantTables(db);
      // Add multi-tenant + sync columns to all major tables
      final tables = ['patients', 'visits', 'medicines', 'reports', 'invoices', 'appointments'];
      for (var table in tables) {
        try { await db.execute('ALTER TABLE $table ADD COLUMN uuid TEXT'); } catch (_) {}
        try { await db.execute('ALTER TABLE $table ADD COLUMN clinic_id TEXT DEFAULT \'default\''); } catch (_) {}
        try { await db.execute('ALTER TABLE $table ADD COLUMN doctor_id TEXT DEFAULT \'default\''); } catch (_) {}
        try { await db.execute('ALTER TABLE $table ADD COLUMN is_synced INTEGER DEFAULT 0'); } catch (_) {}
        try { await db.execute('ALTER TABLE $table ADD COLUMN sync_status TEXT DEFAULT \'pending\''); } catch (_) {}
      }
    }
  }

  Future _createMultiTenantTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS clinics (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        address TEXT DEFAULT '',
        phone TEXT DEFAULT '',
        email TEXT DEFAULT '',
        logo_path TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS doctors (
        id TEXT PRIMARY KEY,
        clinic_id TEXT NOT NULL,
        name TEXT NOT NULL,
        specialization TEXT DEFAULT '',
        phone TEXT DEFAULT '',
        role TEXT DEFAULT 'doctor',
        created_at TEXT NOT NULL,
        FOREIGN KEY (clinic_id) REFERENCES clinics (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        payload TEXT,
        created_at TEXT NOT NULL,
        is_processed INTEGER DEFAULT 0
      )
    ''');
    // Seed defaults
    final now = DateTime.now().toIso8601String();
    await db.insert('clinics', {
      'id': 'default', 'name': 'My Clinic', 'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.insert('doctors', {
      'id': 'default', 'clinic_id': 'default', 'name': 'Doctor', 'role': 'doctor', 'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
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
        patient_id $integerType,
        visit_id INTEGER,
        file_path $textType,
        report_type $textType,
        date $textType,
        category TEXT DEFAULT 'other',
        notes TEXT DEFAULT '',
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE,
        FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE SET NULL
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
    await _createBillingTables(db);
  }

  Future _createBillingTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        visit_id INTEGER,
        invoice_date TEXT NOT NULL,
        subtotal REAL NOT NULL,
        discount_amount REAL DEFAULT 0,
        discount_reason TEXT,
        total_amount REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'unpaid',
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE,
        FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE SET NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        description TEXT NOT NULL,
        item_type TEXT NOT NULL,
        amount REAL NOT NULL,
        FOREIGN KEY (invoice_id) REFERENCES invoices (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        payment_mode TEXT NOT NULL,
        payment_date TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (invoice_id) REFERENCES invoices (id) ON DELETE CASCADE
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
    final result = await db.query('patients', where: 'is_deleted = 0', orderBy: 'name ASC');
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
      where: 'is_deleted = 0 AND (name LIKE ? OR phone LIKE ?)',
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
      where: 'patient_id = ? AND is_deleted = 0',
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
      where: 'visit_id = ? AND is_deleted = 0',
      whereArgs: [visitId],
      orderBy: 'date DESC',
    );
    return result.map((map) => Report.fromMap(map)).toList();
  }

  Future<List<Report>> getReportsForPatient(int patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'reports',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'date DESC',
    );
    return result.map((map) => Report.fromMap(map)).toList();
  }

  Future<List<Report>> getReportsFiltered({required int patientId, String? category}) async {
    final db = await instance.database;
    String where = 'patient_id = ? AND is_deleted = 0';
    List<dynamic> args = [patientId];
    if (category != null && category != 'all') {
      where += ' AND category = ?';
      args.add(category);
    }
    final result = await db.query(
      'reports',
      where: where,
      whereArgs: args,
      orderBy: 'date DESC',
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
      where: 'appointment_date = ? AND is_deleted = 0',
      whereArgs: [date],
      orderBy: 'appointment_time ASC',
    );
    return result.map((map) => Appointment.fromMap(map)).toList();
  }

  Future<List<Appointment>> getAppointmentsForPatient(int patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'appointments',
      where: 'patient_id = ? AND is_deleted = 0',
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
      WHERE a.appointment_date = ? AND a.is_deleted = 0 AND (p.name LIKE ? OR p.phone LIKE ?)
      ORDER BY a.appointment_time ASC
    ''', [date, searchParam, searchParam]);
    return result.map((map) => Appointment.fromMap(map)).toList();
  }

  // ---- Billing CRUD ----

  Future<int> insertInvoice(Invoice invoice) async {
    final db = await instance.database;
    return await db.insert('invoices', invoice.toMap());
  }

  Future<Invoice?> getInvoice(int id) async {
    final db = await instance.database;
    final result = await db.query('invoices', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) return Invoice.fromMap(result.first);
    return null;
  }

  Future<List<Invoice>> getInvoicesForPatient(int patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'invoices',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      orderBy: 'invoice_date DESC',
    );
    return result.map((m) => Invoice.fromMap(m)).toList();
  }

  Future<List<Invoice>> getInvoicesByStatus(String status) async {
    final db = await instance.database;
    final result = await db.query(
      'invoices',
      where: 'status = ? AND is_deleted = 0',
      whereArgs: [status],
      orderBy: 'invoice_date DESC',
    );
    return result.map((m) => Invoice.fromMap(m)).toList();
  }

  Future<List<Invoice>> getAllInvoices() async {
    final db = await instance.database;
    final result = await db.query('invoices', where: 'is_deleted = 0', orderBy: 'invoice_date DESC');
    return result.map((m) => Invoice.fromMap(m)).toList();
  }

  Future<int> updateInvoice(Invoice invoice) async {
    final db = await instance.database;
    return await db.update(
      'invoices',
      invoice.toMap(),
      where: 'id = ?',
      whereArgs: [invoice.id],
    );
  }

  Future<int> insertInvoiceItem(InvoiceItem item) async {
    final db = await instance.database;
    return await db.insert('invoice_items', item.toMap());
  }

  Future<List<InvoiceItem>> getItemsForInvoice(int invoiceId) async {
    final db = await instance.database;
    final result = await db.query(
      'invoice_items',
      where: 'invoice_id = ?',
      whereArgs: [invoiceId],
    );
    return result.map((m) => InvoiceItem.fromMap(m)).toList();
  }

  Future<int> insertPayment(Payment payment) async {
    final db = await instance.database;
    return await db.insert('payments', payment.toMap());
  }

  Future<List<Payment>> getPaymentsForInvoice(int invoiceId) async {
    final db = await instance.database;
    final result = await db.query(
      'payments',
      where: 'invoice_id = ?',
      whereArgs: [invoiceId],
      orderBy: 'payment_date DESC',
    );
    return result.map((m) => Payment.fromMap(m)).toList();
  }

  Future<Map<String, dynamic>> getDailySummary(String date) async {
    final db = await instance.database;
    // Total revenue for the day
    final invoices = await db.query(
      'invoices',
      where: 'invoice_date = ? AND is_deleted = 0',
      whereArgs: [date],
    );
    final invoiceList = invoices.map((m) => Invoice.fromMap(m)).toList();

    // Get all payments for today's invoices
    double totalCash = 0, totalCard = 0, totalUpi = 0, totalOther = 0;
    int unpaidCount = 0;
    double totalRevenue = 0;

    for (var inv in invoiceList) {
      totalRevenue += inv.totalAmount;
      if (inv.status == 'unpaid') unpaidCount++;

      final payments = await getPaymentsForInvoice(inv.id!);
      for (var p in payments) {
        if (p.paymentDate == date) {
          switch (p.paymentMode) {
            case 'cash': totalCash += p.amount; break;
            case 'card': totalCard += p.amount; break;
            case 'upi': totalUpi += p.amount; break;
            default: totalOther += p.amount;
          }
        }
      }
    }

    return {
      'totalRevenue': totalRevenue,
      'totalCash': totalCash,
      'totalCard': totalCard,
      'totalUpi': totalUpi,
      'totalOther': totalOther,
      'unpaidCount': unpaidCount,
      'invoiceCount': invoiceList.length,
      'invoices': invoiceList,
    };
  }

  Future<Invoice?> getInvoiceForVisit(int visitId) async {
    final db = await instance.database;
    final result = await db.query(
      'invoices',
      where: 'visit_id = ?',
      whereArgs: [visitId],
    );
    if (result.isNotEmpty) return Invoice.fromMap(result.first);
    return null;
  }

  // ---- Soft Delete & Restore ----

  Future<void> softDelete(String table, String idColumn, int id) async {
    final db = await instance.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      table,
      {'is_deleted': 1, 'deleted_at': now, 'updated_at': now},
      where: '$idColumn = ?',
      whereArgs: [id],
    );
  }

  Future<void> restoreRecord(String table, String idColumn, int id) async {
    final db = await instance.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      table,
      {'is_deleted': 0, 'deleted_at': null, 'updated_at': now},
      where: '$idColumn = ?',
      whereArgs: [id],
    );
  }

  Future<void> permanentDelete(String table, String idColumn, int id) async {
    final db = await instance.database;
    await db.delete(table, where: '$idColumn = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getDeletedRecords(String table) async {
    final db = await instance.database;
    return await db.query(table, where: 'is_deleted = 1', orderBy: 'deleted_at DESC');
  }

  // ---- Guard: check active records ----

  Future<bool> hasActiveRecords(int patientId) async {
    final db = await instance.database;
    final visits = await db.query('visits',
      where: 'patient_id = ? AND is_deleted = 0', whereArgs: [patientId], limit: 1);
    if (visits.isNotEmpty) return true;
    final invoices = await db.query('invoices',
      where: 'patient_id = ? AND is_deleted = 0', whereArgs: [patientId], limit: 1);
    if (invoices.isNotEmpty) return true;
    final appts = await db.query('appointments',
      where: 'patient_id = ? AND is_deleted = 0', whereArgs: [patientId], limit: 1);
    return appts.isNotEmpty;
  }

  // ---- Audit Log ----

  Future<int> insertAuditLog({
    required String entityType,
    required int entityId,
    required String action,
    required String summary,
  }) async {
    final db = await instance.database;
    return await db.insert('audit_log', {
      'entity_type': entityType,
      'entity_id': entityId,
      'action': action,
      'timestamp': DateTime.now().toIso8601String(),
      'summary': summary,
    });
  }

  Future<List<AuditLog>> getAuditLogs({int limit = 100}) async {
    final db = await instance.database;
    final result = await db.query('audit_log', orderBy: 'timestamp DESC', limit: limit);
    return result.map((m) => AuditLog.fromMap(m)).toList();
  }

  // Backup / Export function
  Future<Map<String, dynamic>> exportDatabaseJson() async {
    final db = await instance.database;
    return {
      'patients': await db.query('patients'),
      'visits': await db.query('visits'),
      'medicines': await db.query('medicines'),
      'reports': await db.query('reports'),
      'invoices': await db.query('invoices'),
      'invoice_items': await db.query('invoice_items'),
      'payments': await db.query('payments'),
      'audit_log': await db.query('audit_log'),
    };
  }
}
