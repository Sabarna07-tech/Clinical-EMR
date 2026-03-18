import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_domain/models/medicine_master.dart';
import 'package:clinic_domain/models/investigation_master.dart';
import 'package:clinic_domain/models/advice_master.dart';
import 'package:clinic_domain/models/diagnosis_template.dart';
import 'package:clinic_domain/models/prescription_template.dart';
import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/invoice_item.dart';
import 'package:clinic_domain/models/payment.dart';
import 'package:clinic_domain/models/audit_log.dart';
import 'package:clinic_domain/models/clinic.dart';
import 'package:clinic_domain/models/doctor.dart';
import 'package:clinic_domain/models/appointment_request.dart';
import 'package:clinic_domain/models/doctor_availability.dart';
import 'package:clinic_domain/models/patient_preferences.dart';
import 'package:clinic_domain/models/inbound_record.dart';
import 'package:clinic_domain/models/patient_vital.dart';
import 'package:clinic_domain/models/blood_glucose_log.dart';
import 'package:clinic_domain/models/bmi_log.dart';
import 'package:clinic_domain/models/insulin_log.dart';
import 'package:clinic_domain/models/health_reminder.dart';
import 'package:clinic_domain/models/patient_communication.dart';
import 'package:clinic_local_cache/utils/master_data_seeder.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('clinic_emr.db');
    return _database!;
  }

  // Testing utility to reset singleton
  void resetDatabaseForTesting() {
    _database = null;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 18, // Phase 27 Communication Hub
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
      onOpen: _onOpenSafetyCheck,
    );
  }

  /// Safety guard: ensure critical tables exist on every open.
  /// This repairs databases that may have been upgraded incompletely.
  Future _onOpenSafetyCheck(Database db) async {
    try {
      // Check if clinics table exists
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='clinics'",
      );
      if (tables.isEmpty) {
        await _createMultiTenantTables(db);
      }
      // Patch any missing soft-delete/timestamp columns on legacy installs
      await _ensureLegacyCompatibilityInDB(db);
    } catch (_) {
      // Best-effort: do not crash on open
    }
  }

  /// Ensures all major tables have is_deleted / soft-delete columns.
  /// Uses try/catch per column so a missing column silently gets added
  /// and an already-existing column silently succeeds.
  Future<void> _ensureLegacyCompatibilityInDB(Database db) async {
    const softDeleteTables = [
      'patients',
      'visits',
      'medicines',
      'reports',
      'appointments',
      'invoices',
      'invoice_items',
    ];
    for (final table in softDeleteTables) {
      final exists = (await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        [table],
      )).isNotEmpty;
      if (!exists) continue;

      final tableInfo = await db.rawQuery('PRAGMA table_info($table)');
      final existingColumns = tableInfo
          .map((col) => col['name'] as String)
          .toSet();

      if (!existingColumns.contains('is_deleted')) {
        await db.execute(
          'ALTER TABLE $table ADD COLUMN is_deleted INTEGER DEFAULT 0',
        );
      }
      if (!existingColumns.contains('deleted_at')) {
        await db.execute('ALTER TABLE $table ADD COLUMN deleted_at TEXT');
      }
      if (!existingColumns.contains('updated_at')) {
        await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT');
      }
    }
  }

  // ── Schema utility helpers ──

  /// Returns true if [tableName] exists in the database.
  Future<bool> tableExists(String tableName) async {
    final db = await instance.database;
    final result = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
      [tableName],
    );
    return result.isNotEmpty;
  }

  /// Returns true if [columnName] exists in [tableName].
  Future<bool> columnExists(String tableName, String columnName) async {
    final db = await instance.database;
    final tableInfo = await db.rawQuery('PRAGMA table_info($tableName)');
    return tableInfo.any((col) => col['name'] as String == columnName);
  }

  /// Adds [columnName] with [definition] to [tableName] if it does not already exist.
  Future<void> ensureColumn(
    String tableName,
    String columnName,
    String definition,
  ) async {
    final db = await instance.database;
    try {
      await db.execute(
        'ALTER TABLE $tableName ADD COLUMN $columnName $definition',
      );
    } catch (_) {
      // Column already exists — safe to ignore
    }
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE visits ADD COLUMN advice TEXT DEFAULT ""');
      await db.execute(
        'ALTER TABLE visits ADD COLUMN investigation TEXT DEFAULT ""',
      );
    }
    if (oldVersion < 4) {
      await _createMasterTables(db);
      await _seedMasterData(db);
    }
    if (oldVersion < 5) {
      await db.execute(
        'ALTER TABLE patients ADD COLUMN allergies TEXT DEFAULT ""',
      );
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE appointments (
          id TEXT PRIMARY KEY,
          patient_id TEXT NOT NULL,
          appointment_date TEXT NOT NULL,
          appointment_time TEXT NOT NULL,
          status TEXT NOT NULL,
          reason TEXT,
          notes TEXT,
          follow_up_from_visit_id TEXT,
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
          report_id TEXT PRIMARY KEY,
          patient_id TEXT NOT NULL DEFAULT 0,
          visit_id TEXT,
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
      final tables = [
        'patients',
        'visits',
        'medicines',
        'reports',
        'invoices',
        'appointments',
      ];
      for (var table in tables) {
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN is_deleted INTEGER DEFAULT 0',
          );
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE $table ADD COLUMN deleted_at TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT');
        } catch (_) {}
      }
      // Create audit_log table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS audit_log (
          id TEXT PRIMARY KEY,
          entity_type TEXT NOT NULL,
          entity_id TEXT NOT NULL,
          action TEXT NOT NULL,
          timestamp TEXT NOT NULL,
          summary TEXT DEFAULT ''
        )
      ''');
    }
    if (oldVersion < 10) {
      await _createMultiTenantTables(db);
      // Add multi-tenant + sync columns to all major tables
      final tables = [
        'patients',
        'visits',
        'medicines',
        'reports',
        'invoices',
        'appointments',
      ];
      for (var table in tables) {
        try {
          await db.execute('ALTER TABLE $table ADD COLUMN uuid TEXT');
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN clinic_id TEXT DEFAULT \'default\'',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN doctor_id TEXT DEFAULT \'default\'',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN is_synced INTEGER DEFAULT 0',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN sync_status TEXT DEFAULT \'pending\'',
          );
        } catch (_) {}
      }
    }
    if (oldVersion < 11) {
      // Recreate clinics and doctors tables for full profile schema
      await db.execute('DROP TABLE IF EXISTS clinics');
      await db.execute('DROP TABLE IF EXISTS doctors');

      await db.execute('''
        CREATE TABLE clinics (
          id TEXT PRIMARY KEY,
          clinic_name TEXT NOT NULL,
          clinic_address TEXT DEFAULT '',
          clinic_phone TEXT DEFAULT '',
          email TEXT,
          logo_path TEXT,
          consultation_fee REAL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0,
          is_synced INTEGER DEFAULT 0,
          sync_status TEXT DEFAULT 'pending'
        )
      ''');

      await db.execute('''
        CREATE TABLE doctors (
          id TEXT PRIMARY KEY,
          clinic_id TEXT NOT NULL,
          full_name TEXT NOT NULL,
          qualification TEXT NOT NULL,
          specialization_code TEXT NOT NULL,
          specialization_label TEXT NOT NULL,
          custom_specialization TEXT,
          registration_number TEXT NOT NULL,
          phone TEXT,
          email TEXT,
          signature_path TEXT,
          preferred_prescription_language TEXT DEFAULT 'en',
          role TEXT DEFAULT 'doctor',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          is_deleted INTEGER DEFAULT 0,
          is_synced INTEGER DEFAULT 0,
          sync_status TEXT DEFAULT 'pending',
          FOREIGN KEY (clinic_id) REFERENCES clinics (id) ON DELETE CASCADE
        )
      ''');
    }
    if (oldVersion < 12) {
      // Phase 21: Patient Channel Readiness
      // Add source-aware columns to appointments and reports
      final tables = ['appointments', 'reports'];
      for (var table in tables) {
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN source_type TEXT DEFAULT "doctor_app"',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN source_reference_id TEXT',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN sync_status TEXT DEFAULT "local_only"',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN created_by_role TEXT',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE $table ADD COLUMN last_reviewed_at TEXT',
          );
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE $table ADD COLUMN review_status TEXT');
        } catch (_) {}
      }

      await _createInboundTables(db);
    }
    if (oldVersion < 13) {
      // Phase 22: Doctor Public Profile and Discoverability
      // Clinics
      try {
        await db.execute(
          'ALTER TABLE clinics ADD COLUMN map_display_address TEXT',
        );
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE clinics ADD COLUMN city TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE clinics ADD COLUMN state TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE clinics ADD COLUMN pincode TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE clinics ADD COLUMN geo_placeholder TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE clinics ADD COLUMN clinic_timings TEXT');
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE clinics ADD COLUMN walk_in_supported INTEGER DEFAULT 1',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE clinics ADD COLUMN appointment_only_flag INTEGER DEFAULT 0',
        );
      } catch (_) {}

      // Doctors
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN doctor_code TEXT DEFAULT ""',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN display_name TEXT DEFAULT ""',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN professional_bio TEXT DEFAULT ""',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN profile_photo_path TEXT',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN consultation_modes TEXT DEFAULT "in_person"',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN years_of_experience INTEGER',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN languages_supported TEXT DEFAULT "[\\"en\\"]"',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN discoverable_flag INTEGER DEFAULT 0',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN accepting_new_patients_flag INTEGER DEFAULT 1',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN default_consultation_duration_minutes INTEGER DEFAULT 15',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN specialty_tags TEXT DEFAULT "[]"',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE doctors ADD COLUMN sub_specialty_tags TEXT',
        );
      } catch (_) {}
    }
    if (oldVersion < 14) {
      // Phase 23: Appointment Request Inbox and Slot Management
      await _createAppointmentRequestTables(db);
    }
    if (oldVersion < 15) {
      // Phase 24: Extended Patient Profile
      try {
        await db.execute(
          'ALTER TABLE patients ADD COLUMN profile_photo_path TEXT',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE patients ADD COLUMN alternate_mobile TEXT',
        );
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE patients ADD COLUMN date_of_birth TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE patients ADD COLUMN blood_group TEXT');
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE patients ADD COLUMN preferred_language TEXT DEFAULT 'en'",
        );
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE patients ADD COLUMN address_line TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE patients ADD COLUMN city TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE patients ADD COLUMN state TEXT');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE patients ADD COLUMN pincode TEXT');
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE patients ADD COLUMN emergency_contact TEXT',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE patients ADD COLUMN emergency_phone TEXT',
        );
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE patients ADD COLUMN profile_source TEXT DEFAULT 'entered_by_doctor'",
        );
      } catch (_) {}
      await _createPatientPreferencesTable(db);
    }
    if (oldVersion < 16) {
      // Phase 25: Shared Records Intake Center
      try {
        await db.execute(
          "ALTER TABLE inbound_records ADD COLUMN category TEXT DEFAULT 'other'",
        );
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE inbound_records ADD COLUMN title TEXT DEFAULT 'Untitled Record'",
        );
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE inbound_records ADD COLUMN file_path TEXT",
        );
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE inbound_records ADD COLUMN report_date TEXT",
        );
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE inbound_records ADD COLUMN extracted_summary TEXT",
        );
      } catch (_) {}
      try {
        await db.execute("ALTER TABLE inbound_records ADD COLUMN tags TEXT");
      } catch (_) {}
    }
    if (oldVersion < 17) {
      // Phase 26: Remote Monitoring
      await _createMonitoringTables(db);
    }
    if (oldVersion < 18) {
      // Phase 27: Communication Hub
      await _createCommunicationsTable(db);
    }
  }

  Future _createInboundTables(Database db) async {
    const inboundFields = '''
      id TEXT PRIMARY KEY,
      patient_id TEXT,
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
    ''';

    await db.execute(
      'CREATE TABLE IF NOT EXISTS patient_requests ($inboundFields)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS inbound_records ($inboundFields)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS inbound_vitals ($inboundFields)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS patient_profile_updates ($inboundFields)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS communication_events ($inboundFields)',
    );
  }

  Future _createMultiTenantTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS clinics (
        id TEXT PRIMARY KEY,
        clinic_name TEXT NOT NULL,
        clinic_address TEXT DEFAULT '',
        clinic_phone TEXT DEFAULT '',
        email TEXT,
        logo_path TEXT,
        consultation_fee REAL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        is_synced INTEGER DEFAULT 0,
        sync_status TEXT DEFAULT 'pending',
        map_display_address TEXT,
        city TEXT,
        state TEXT,
        pincode TEXT,
        geo_placeholder TEXT,
        clinic_timings TEXT,
        walk_in_supported INTEGER DEFAULT 1,
        appointment_only_flag INTEGER DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS doctors (
        id TEXT PRIMARY KEY,
        clinic_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        qualification TEXT NOT NULL,
        specialization_code TEXT NOT NULL,
        specialization_label TEXT NOT NULL,
        custom_specialization TEXT,
        registration_number TEXT NOT NULL,
        phone TEXT,
        email TEXT,
        signature_path TEXT,
        preferred_prescription_language TEXT DEFAULT 'en',
        role TEXT DEFAULT 'doctor',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        is_synced INTEGER DEFAULT 0,
        sync_status TEXT DEFAULT 'pending',
        doctor_code TEXT DEFAULT '',
        display_name TEXT DEFAULT '',
        professional_bio TEXT DEFAULT '',
        profile_photo_path TEXT,
        consultation_modes TEXT DEFAULT 'in_person',
        years_of_experience INTEGER,
        languages_supported TEXT DEFAULT '["en"]',
        discoverable_flag INTEGER DEFAULT 0,
        accepting_new_patients_flag INTEGER DEFAULT 1,
        default_consultation_duration_minutes INTEGER DEFAULT 15,
        specialty_tags TEXT DEFAULT '[]',
        sub_specialty_tags TEXT,
        FOREIGN KEY (clinic_id) REFERENCES clinics (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        payload TEXT,
        created_at TEXT NOT NULL,
        is_processed INTEGER DEFAULT 0
      )
    ''');
  }

  Future _createMasterTables(Database db) async {
    const idType = 'TEXT PRIMARY KEY';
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
    const idType = 'TEXT PRIMARY KEY';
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
        allergies TEXT DEFAULT "",
        is_deleted INTEGER DEFAULT 0,
        deleted_at TEXT,
        updated_at TEXT,
        profile_photo_path TEXT,
        alternate_mobile TEXT,
        date_of_birth TEXT,
        blood_group TEXT,
        preferred_language TEXT DEFAULT 'en',
        address_line TEXT,
        city TEXT,
        state TEXT,
        pincode TEXT,
        emergency_contact TEXT,
        emergency_phone TEXT,
        profile_source TEXT DEFAULT 'entered_by_doctor'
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
        is_deleted INTEGER DEFAULT 0,
        deleted_at TEXT,
        updated_at TEXT,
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
        is_deleted INTEGER DEFAULT 0,
        deleted_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE reports (
        report_id $idType,
        patient_id $integerType,
        visit_id TEXT,
        file_path $textType,
        report_type $textType,
        date $textType,
        category TEXT DEFAULT 'other',
        notes TEXT DEFAULT '',
        source_type TEXT DEFAULT 'doctor_app',
        source_reference_id TEXT,
        sync_status TEXT DEFAULT 'local_only',
        created_by_role TEXT,
        last_reviewed_at TEXT,
        review_status TEXT,
        is_deleted INTEGER DEFAULT 0,
        deleted_at TEXT,
        updated_at TEXT,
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
        follow_up_from_visit_id TEXT,
        source_type TEXT DEFAULT 'doctor_app',
        source_reference_id TEXT,
        sync_status TEXT DEFAULT 'local_only',
        created_by_role TEXT,
        last_reviewed_at TEXT,
        review_status TEXT,
        is_deleted INTEGER DEFAULT 0,
        deleted_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS audit_log (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        summary TEXT DEFAULT ''
      )
    ''');

    await _createMultiTenantTables(db);

    await _createMasterTables(db);
    await _seedMasterData(db);
    await _createBillingTables(db);
    await _createInboundTables(db);
    await _createAppointmentRequestTables(db);
    await _createPatientPreferencesTable(db);
    await _createMonitoringTables(db);
    await _createCommunicationsTable(db);
  }

  Future _createPatientPreferencesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS patient_preferences (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        preferred_language TEXT DEFAULT 'en',
        communication_mode TEXT DEFAULT 'phone',
        allow_reminders INTEGER DEFAULT 1,
        allow_follow_up_messages INTEGER DEFAULT 1,
        allow_report_notifications INTEGER DEFAULT 1,
        consent_status TEXT,
        share_records_preference TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');
  }

  Future _createAppointmentRequestTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS appointment_requests (
        id TEXT PRIMARY KEY,
        patient_id TEXT,
        requester_name TEXT NOT NULL,
        requester_phone TEXT NOT NULL,
        preferred_date TEXT NOT NULL,
        preferred_time_range TEXT NOT NULL,
        specialty TEXT,
        reason_for_visit TEXT,
        source_type TEXT DEFAULT 'patient_app',
        status TEXT DEFAULT 'pending',
        notes TEXT,
        linked_appointment_id TEXT,
        proposed_new_slot TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS doctor_availability (
        id TEXT PRIMARY KEY,
        doctor_id TEXT NOT NULL,
        working_days TEXT DEFAULT '["Mon","Tue","Wed","Thu","Fri","Sat"]',
        clinic_timings TEXT DEFAULT '{"start":"09:00","end":"17:00"}',
        slot_duration_minutes INTEGER DEFAULT 15,
        buffer_time_minutes INTEGER DEFAULT 5,
        max_appointments_per_slot INTEGER DEFAULT 1,
        blocked_dates TEXT,
        leave_dates TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future _createBillingTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoices (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        visit_id TEXT,
        invoice_date TEXT NOT NULL,
        subtotal REAL NOT NULL,
        discount_amount REAL DEFAULT 0,
        discount_reason TEXT,
        total_amount REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'unpaid',
        is_deleted INTEGER DEFAULT 0,
        deleted_at TEXT,
        updated_at TEXT,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE,
        FOREIGN KEY (visit_id) REFERENCES visits (visit_id) ON DELETE SET NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoice_items (
        id TEXT PRIMARY KEY,
        invoice_id TEXT NOT NULL,
        description TEXT NOT NULL,
        item_type TEXT NOT NULL,
        amount REAL NOT NULL,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (invoice_id) REFERENCES invoices (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS payments (
        id TEXT PRIMARY KEY,
        invoice_id TEXT NOT NULL,
        amount REAL NOT NULL,
        payment_mode TEXT NOT NULL,
        payment_date TEXT NOT NULL,
        notes TEXT,
        is_deleted INTEGER DEFAULT 0,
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
    final result = await db.query(
      'patients',
      where: 'is_deleted = 0',
      orderBy: 'name ASC',
    );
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

  Future<List<Visit>> getVisitsForPatient(String patientId) async {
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

  Future<List<Medicine>> getMedicinesForVisit(String visitId) async {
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

  Future<List<Report>> getReportsForVisit(String visitId) async {
    final db = await instance.database;
    final result = await db.query(
      'reports',
      where: 'visit_id = ? AND is_deleted = 0',
      whereArgs: [visitId],
      orderBy: 'date DESC',
    );
    return result.map((map) => Report.fromMap(map)).toList();
  }

  Future<List<Report>> getReportsForPatient(String patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'reports',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'date DESC',
    );
    return result.map((map) => Report.fromMap(map)).toList();
  }

  Future<List<Report>> getReportsFiltered({
    required String patientId,
    String? category,
  }) async {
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
      where:
          'brand_name LIKE ? OR generic_name LIKE ? OR search_keywords LIKE ?',
      whereArgs: [searchParam, searchParam, searchParam],
      orderBy: 'brand_name ASC',
      limit: 20,
    );
    return result.map((map) => MedicineMaster.fromMap(map)).toList();
  }

  Future<MedicineMaster?> getMedicineMasterById(String id) async {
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
    final result = await db.query(
      'diagnosis_template',
      orderBy: 'diagnosis_name ASC',
    );
    return result.map((map) => DiagnosisTemplate.fromMap(map)).toList();
  }

  Future<List<PrescriptionTemplate>> getPrescriptionTemplates(
    String diagnosisTemplateId,
  ) async {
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

  Future<List<Appointment>> getAppointmentsForPatient(String patientId) async {
    final db = await instance.database;
    final result = await db.query(
      'appointments',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'appointment_date DESC, appointment_time DESC',
    );
    return result.map((map) => Appointment.fromMap(map)).toList();
  }

  Future<List<Appointment>> searchAppointmentsByPatientNameOrPhone(
    String query,
    String date,
  ) async {
    // Requires a JOIN with the patients table
    final db = await instance.database;
    final String searchParam = '%$query%';
    final result = await db.rawQuery(
      '''
      SELECT a.* FROM appointments a
      INNER JOIN patients p ON a.patient_id = p.patient_id
      WHERE a.appointment_date = ? AND a.is_deleted = 0 AND (p.name LIKE ? OR p.phone LIKE ?)
      ORDER BY a.appointment_time ASC
    ''',
      [date, searchParam, searchParam],
    );
    return result.map((map) => Appointment.fromMap(map)).toList();
  }

  // ---- Billing CRUD ----

  Future<int> insertInvoice(Invoice invoice) async {
    final db = await instance.database;
    return await db.insert('invoices', invoice.toMap());
  }

  Future<Invoice?> getInvoice(String id) async {
    final db = await instance.database;
    final result = await db.query('invoices', where: 'id = ?', whereArgs: [id]);
    if (result.isNotEmpty) return Invoice.fromMap(result.first);
    return null;
  }

  Future<List<Invoice>> getInvoicesForPatient(String patientId) async {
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
    final result = await db.query(
      'invoices',
      where: 'is_deleted = 0',
      orderBy: 'invoice_date DESC',
    );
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

  Future<List<InvoiceItem>> getItemsForInvoice(String invoiceId) async {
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

  Future<List<Payment>> getPaymentsForInvoice(String invoiceId) async {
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
            case 'cash':
              totalCash += p.amount;
              break;
            case 'card':
              totalCard += p.amount;
              break;
            case 'upi':
              totalUpi += p.amount;
              break;
            default:
              totalOther += p.amount;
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

  Future<Invoice?> getInvoiceForVisit(String visitId) async {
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

  Future<void> softDelete(String table, String idColumn, String id) async {
    final db = await instance.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      table,
      {'is_deleted': 1, 'deleted_at': now, 'updated_at': now},
      where: '$idColumn = ?',
      whereArgs: [id],
    );
  }

  Future<void> restoreRecord(String table, String idColumn, String id) async {
    final db = await instance.database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      table,
      {'is_deleted': 0, 'deleted_at': null, 'updated_at': now},
      where: '$idColumn = ?',
      whereArgs: [id],
    );
  }

  Future<void> permanentDelete(String table, String idColumn, String id) async {
    final db = await instance.database;
    await db.delete(table, where: '$idColumn = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getDeletedRecords(String table) async {
    final db = await instance.database;
    return await db.query(
      table,
      where: 'is_deleted = 1',
      orderBy: 'deleted_at DESC',
    );
  }

  // ---- Guard: check active records ----

  Future<bool> hasActiveRecords(String patientId) async {
    final db = await instance.database;
    final visits = await db.query(
      'visits',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      limit: 1,
    );
    if (visits.isNotEmpty) return true;
    final invoices = await db.query(
      'invoices',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      limit: 1,
    );
    if (invoices.isNotEmpty) return true;
    final appts = await db.query(
      'appointments',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      limit: 1,
    );
    return appts.isNotEmpty;
  }

  // ---- Audit Log ----

  Future<int> insertAuditLog({
    required String entityType,
    required String entityId,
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
    final result = await db.query(
      'audit_log',
      orderBy: 'timestamp DESC',
      limit: limit,
    );
    return result.map((m) => AuditLog.fromMap(m)).toList();
  }

  // ---- Clinic & Doctor Profiles ----

  Future<Clinic?> getClinicProfile() async {
    try {
      final db = await instance.database;
      final res = await db.query('clinics', where: 'is_deleted = 0', limit: 1);
      if (res.isNotEmpty) {
        return Clinic.fromMap(res.first);
      }
    } catch (_) {
      // Table might not exist on corrupted upgrades — return null gracefully
    }
    return null;
  }

  Future<void> saveClinicProfile(Clinic clinic) async {
    final db = await instance.database;
    await db.insert(
      'clinics',
      clinic.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateClinicProfile(Clinic clinic) async {
    final db = await instance.database;
    await db.update(
      'clinics',
      clinic.toMap(),
      where: 'id = ?',
      whereArgs: [clinic.id],
    );
  }

  Future<Doctor?> getActiveDoctor() async {
    try {
      final db = await instance.database;
      final res = await db.query('doctors', where: 'is_deleted = 0', limit: 1);
      if (res.isNotEmpty) {
        return Doctor.fromMap(res.first);
      }
    } catch (_) {
      // Table might not exist on corrupted upgrades — return null gracefully
    }
    return null;
  }

  Future<void> saveDoctorProfile(Doctor doctor) async {
    final db = await instance.database;
    await db.insert(
      'doctors',
      doctor.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateDoctorProfile(Doctor doctor) async {
    final db = await instance.database;
    await db.update(
      'doctors',
      doctor.toMap(),
      where: 'id = ?',
      whereArgs: [doctor.id],
    );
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

  // Appointment Requests CRUD
  Future<int> insertAppointmentRequest(AppointmentRequest request) async {
    final db = await instance.database;
    final map = request.toMap();
    map.remove('id');
    return await db.insert('appointment_requests', map);
  }

  Future<List<AppointmentRequest>> getAppointmentRequestsByStatus(
    String status,
  ) async {
    final db = await instance.database;
    final result = await db.query(
      'appointment_requests',
      where: 'status = ?',
      whereArgs: [status],
      orderBy: 'created_at DESC',
    );
    return result.map((map) => AppointmentRequest.fromMap(map)).toList();
  }

  Future<List<AppointmentRequest>> getAllAppointmentRequests() async {
    final db = await instance.database;
    final result = await db.query(
      'appointment_requests',
      orderBy: 'created_at DESC',
    );
    return result.map((map) => AppointmentRequest.fromMap(map)).toList();
  }

  Future<int> updateAppointmentRequest(AppointmentRequest request) async {
    final db = await instance.database;
    return await db.update(
      'appointment_requests',
      request.toMap(),
      where: 'id = ?',
      whereArgs: [request.id],
    );
  }

  Future<int> getPendingRequestCount() async {
    final db = await instance.database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as cnt FROM appointment_requests WHERE status = 'pending'",
    );
    return result.first['cnt'] as int? ?? 0;
  }

  // Doctor Availability CRUD
  Future<void> saveDoctorAvailability(DoctorAvailability availability) async {
    final db = await instance.database;
    await db.insert(
      'doctor_availability',
      availability.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<DoctorAvailability?> getDoctorAvailability(String doctorId) async {
    final db = await instance.database;
    final res = await db.query(
      'doctor_availability',
      where: 'doctor_id = ?',
      whereArgs: [doctorId],
      limit: 1,
    );
    if (res.isNotEmpty) {
      return DoctorAvailability.fromMap(res.first);
    }
    return null;
  }

  Future<void> updateDoctorAvailability(DoctorAvailability availability) async {
    final db = await instance.database;
    await db.update(
      'doctor_availability',
      availability.toMap(),
      where: 'id = ?',
      whereArgs: [availability.id],
    );
  }

  // Patient Preferences CRUD
  Future<void> savePatientPreferences(PatientPreferences prefs) async {
    final db = await instance.database;
    final map = prefs.toMap();
    map.remove('id');
    await db.insert(
      'patient_preferences',
      map,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<PatientPreferences?> getPatientPreferences(String patientId) async {
    final db = await instance.database;
    final res = await db.query(
      'patient_preferences',
      where: 'patient_id = ?',
      whereArgs: [patientId],
      limit: 1,
    );
    if (res.isNotEmpty) {
      return PatientPreferences.fromMap(res.first);
    }
    return null;
  }

  Future<void> updatePatientPreferences(PatientPreferences prefs) async {
    final db = await instance.database;
    await db.update(
      'patient_preferences',
      prefs.toMap(),
      where: 'id = ?',
      whereArgs: [prefs.id],
    );
  }

  // Phase 25: Shared Records Intake Center (Inbound Records CRUD)
  Future<int> insertInboundRecord(InboundRecord record) async {
    final db = await instance.database;
    final map = record.toMap();
    map.remove('id'); // let SQLite autoincrement
    return await db.insert('inbound_records', map);
  }

  Future<List<InboundRecord>> getInboundRecords({String? status}) async {
    final db = await instance.database;
    final where = status != null
        ? 'is_deleted = 0 AND review_status = ?'
        : 'is_deleted = 0';
    final args = status != null ? [status] : null;

    final result = await db.query(
      'inbound_records',
      where: where,
      whereArgs: args,
      orderBy: 'created_at DESC',
    );
    return result.map((map) => InboundRecord.fromMap(map)).toList();
  }

  Future<int> getPendingInboundRecordCount() async {
    final db = await instance.database;
    final res = await db.rawQuery(
      "SELECT COUNT(*) FROM inbound_records WHERE is_deleted = 0 AND review_status = 'pending'",
    );
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<InboundRecord?> getInboundRecordById(String id) async {
    final db = await instance.database;
    final res = await db.query(
      'inbound_records',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (res.isNotEmpty) return InboundRecord.fromMap(res.first);
    return null;
  }

  Future<int> updateInboundRecord(InboundRecord record) async {
    final db = await instance.database;
    return await db.update(
      'inbound_records',
      record.toMap(),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<int> deleteInboundRecord(String id) async {
    final db = await instance.database;
    return await db.update(
      'inbound_records',
      {'is_deleted': 1, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ────────────────────────────────────────────────
  // Phase 26: Remote Monitoring Tables & CRUD
  // ────────────────────────────────────────────────

  Future _createMonitoringTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS patient_vitals (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        vital_type TEXT NOT NULL,
        value REAL NOT NULL,
        value2 REAL,
        unit TEXT NOT NULL,
        source_type TEXT DEFAULT 'doctor_app',
        recorded_at TEXT NOT NULL,
        entered_by TEXT DEFAULT 'doctor',
        review_status TEXT DEFAULT 'unreviewed',
        notes TEXT,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS blood_glucose_logs (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        glucose_type TEXT NOT NULL,
        value REAL NOT NULL,
        source_type TEXT DEFAULT 'doctor_app',
        recorded_at TEXT NOT NULL,
        entered_by TEXT DEFAULT 'doctor',
        review_status TEXT DEFAULT 'unreviewed',
        notes TEXT,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bmi_logs (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        weight REAL NOT NULL,
        height REAL NOT NULL,
        bmi REAL NOT NULL,
        source_type TEXT DEFAULT 'doctor_app',
        recorded_at TEXT NOT NULL,
        entered_by TEXT DEFAULT 'doctor',
        review_status TEXT DEFAULT 'unreviewed',
        notes TEXT,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS insulin_logs (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        insulin_type TEXT NOT NULL,
        dose REAL NOT NULL,
        brand_name TEXT,
        source_type TEXT DEFAULT 'doctor_app',
        recorded_at TEXT NOT NULL,
        entered_by TEXT DEFAULT 'doctor',
        review_status TEXT DEFAULT 'unreviewed',
        notes TEXT,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS patient_health_reminders (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        reminder_type TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT,
        scheduled_at TEXT NOT NULL,
        status TEXT DEFAULT 'pending',
        source_type TEXT DEFAULT 'doctor_app',
        notes TEXT,
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');
  }

  // --- Patient Vitals ---
  Future<int> insertVital(PatientVital v) async {
    final db = await instance.database;
    final map = v.toMap();
    map.remove('id');
    return await db.insert('patient_vitals', map);
  }

  Future<List<PatientVital>> getVitalsForPatient(String patientId) async {
    final db = await instance.database;
    final res = await db.query(
      'patient_vitals',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'recorded_at DESC',
    );
    return res.map((m) => PatientVital.fromMap(m)).toList();
  }

  Future<int> updateVitalReviewStatus(String id, String status) async {
    final db = await instance.database;
    return await db.update(
      'patient_vitals',
      {'review_status': status},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // --- Blood Glucose ---
  Future<int> insertGlucoseLog(BloodGlucoseLog g) async {
    final db = await instance.database;
    final map = g.toMap();
    map.remove('id');
    return await db.insert('blood_glucose_logs', map);
  }

  Future<List<BloodGlucoseLog>> getGlucoseLogsForPatient(
    String patientId,
  ) async {
    final db = await instance.database;
    final res = await db.query(
      'blood_glucose_logs',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'recorded_at DESC',
    );
    return res.map((m) => BloodGlucoseLog.fromMap(m)).toList();
  }

  Future<int> updateGlucoseReviewStatus(String id, String status) async {
    final db = await instance.database;
    return await db.update(
      'blood_glucose_logs',
      {'review_status': status},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // --- BMI Logs ---
  Future<int> insertBmiLog(BmiLog b) async {
    final db = await instance.database;
    final map = b.toMap();
    map.remove('id');
    return await db.insert('bmi_logs', map);
  }

  Future<List<BmiLog>> getBmiLogsForPatient(String patientId) async {
    final db = await instance.database;
    final res = await db.query(
      'bmi_logs',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'recorded_at DESC',
    );
    return res.map((m) => BmiLog.fromMap(m)).toList();
  }

  // --- Insulin Logs ---
  Future<int> insertInsulinLog(InsulinLog i) async {
    final db = await instance.database;
    final map = i.toMap();
    map.remove('id');
    return await db.insert('insulin_logs', map);
  }

  Future<List<InsulinLog>> getInsulinLogsForPatient(String patientId) async {
    final db = await instance.database;
    final res = await db.query(
      'insulin_logs',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'recorded_at DESC',
    );
    return res.map((m) => InsulinLog.fromMap(m)).toList();
  }

  // --- Health Reminders ---
  Future<int> insertHealthReminder(HealthReminder r) async {
    final db = await instance.database;
    final map = r.toMap();
    map.remove('id');
    return await db.insert('patient_health_reminders', map);
  }

  Future<List<HealthReminder>> getRemindersForPatient(String patientId) async {
    final db = await instance.database;
    final res = await db.query(
      'patient_health_reminders',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'scheduled_at DESC',
    );
    return res.map((m) => HealthReminder.fromMap(m)).toList();
  }

  // --- Monitoring Dashboard Counts ---
  Future<int> getUnreviewedVitalsCount() async {
    final db = await instance.database;
    final res = await db.rawQuery(
      "SELECT COUNT(*) FROM patient_vitals WHERE is_deleted = 0 AND review_status = 'unreviewed'",
    );
    return Sqflite.firstIntValue(res) ?? 0;
  }

  Future<int> getUnreviewedGlucoseCount() async {
    final db = await instance.database;
    final res = await db.rawQuery(
      "SELECT COUNT(*) FROM blood_glucose_logs WHERE is_deleted = 0 AND review_status = 'unreviewed'",
    );
    return Sqflite.firstIntValue(res) ?? 0;
  }

  /// Returns patients who have at least one unreviewed vital or glucose log,
  /// together with a combined unreviewed count — ordered by count descending.
  Future<List<Map<String, dynamic>>>
  getPatientsWithUnreviewedMonitoring() async {
    final db = await instance.database;
    final res = await db.rawQuery("""
      SELECT p.patient_id, p.name,
        (SELECT COUNT(*) FROM patient_vitals
          WHERE patient_id = p.patient_id AND is_deleted = 0 AND review_status = 'unreviewed') +
        (SELECT COUNT(*) FROM blood_glucose_logs
          WHERE patient_id = p.patient_id AND is_deleted = 0 AND review_status = 'unreviewed') AS count
      FROM patients p
      WHERE p.is_deleted = 0 AND (
        EXISTS (SELECT 1 FROM patient_vitals WHERE patient_id = p.patient_id AND is_deleted = 0 AND review_status = 'unreviewed')
        OR EXISTS (SELECT 1 FROM blood_glucose_logs WHERE patient_id = p.patient_id AND is_deleted = 0 AND review_status = 'unreviewed')
      )
      ORDER BY count DESC, p.name ASC
    """);
    return res.map((r) => Map<String, dynamic>.from(r)).toList();
  }

  // ────────────────────────────────────────────────
  // Phase 27: Communication Hub
  // ────────────────────────────────────────────────

  Future _createCommunicationsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS patient_communications (
        id TEXT PRIMARY KEY,
        patient_id TEXT NOT NULL,
        type TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        language TEXT DEFAULT 'en',
        status TEXT DEFAULT 'draft',
        channel TEXT DEFAULT 'local_print',
        created_at TEXT NOT NULL,
        source_type TEXT DEFAULT 'doctor_app',
        is_deleted INTEGER DEFAULT 0,
        FOREIGN KEY (patient_id) REFERENCES patients (patient_id) ON DELETE CASCADE
      )
    ''');
  }

  Future<int> insertCommunication(PatientCommunication c) async {
    final db = await instance.database;
    final map = c.toMap();
    map.remove('id');
    return await db.insert('patient_communications', map);
  }

  Future<List<PatientCommunication>> getCommunicationsForPatient(
    String patientId,
  ) async {
    final db = await instance.database;
    final res = await db.query(
      'patient_communications',
      where: 'patient_id = ? AND is_deleted = 0',
      whereArgs: [patientId],
      orderBy: 'created_at DESC',
    );
    return res.map((m) => PatientCommunication.fromMap(m)).toList();
  }

  Future<int> updateCommunication(PatientCommunication c) async {
    final db = await instance.database;
    return await db.update(
      'patient_communications',
      c.toMap(),
      where: 'id = ?',
      whereArgs: [c.id],
    );
  }

  Future<int> getTodaysCommunicationCount() async {
    final db = await instance.database;
    final today = DateTime.now().toIso8601String().split('T').first;
    final res = await db.rawQuery(
      "SELECT COUNT(*) FROM patient_communications WHERE is_deleted = 0 AND (status = 'draft' OR status = 'queued') AND created_at LIKE ?",
      ['$today%'],
    );
    return Sqflite.firstIntValue(res) ?? 0;
  }
}
