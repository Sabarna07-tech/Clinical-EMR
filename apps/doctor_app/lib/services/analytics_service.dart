import 'package:clinic_local_cache/database_helper.dart';

class AnalyticsService {
  static final _db = DatabaseHelper.instance;

  /// Daily patient count within date range
  static Future<List<Map<String, dynamic>>> dailyPatientCount(String fromDate, String toDate) async {
    final db = await _db.database;
    return await db.rawQuery('''
      SELECT DATE(date) as visit_date, COUNT(DISTINCT patient_id) as patient_count
      FROM visits
      WHERE is_deleted = 0 AND DATE(date) BETWEEN ? AND ?
      GROUP BY DATE(date)
      ORDER BY visit_date ASC
    ''', [fromDate, toDate]);
  }

  /// New vs returning patients in date range
  static Future<Map<String, int>> newVsReturning(String fromDate, String toDate) async {
    final db = await _db.database;
    // Patients whose first visit is within range = new
    final result = await db.rawQuery('''
      SELECT patient_id, MIN(DATE(date)) as first_visit
      FROM visits
      WHERE is_deleted = 0
      GROUP BY patient_id
      HAVING first_visit BETWEEN ? AND ?
    ''', [fromDate, toDate]);
    final newCount = result.length;

    // Total distinct patients who visited in range
    final totalResult = await db.rawQuery('''
      SELECT COUNT(DISTINCT patient_id) as total
      FROM visits
      WHERE is_deleted = 0 AND DATE(date) BETWEEN ? AND ?
    ''', [fromDate, toDate]);
    final total = totalResult.first['total'] as int? ?? 0;

    return {'new': newCount, 'returning': total - newCount, 'total': total};
  }

  /// Visit count by date range
  static Future<int> visitCount(String fromDate, String toDate) async {
    final db = await _db.database;
    final result = await db.rawQuery('''
      SELECT COUNT(*) as cnt FROM visits
      WHERE is_deleted = 0 AND DATE(date) BETWEEN ? AND ?
    ''', [fromDate, toDate]);
    return result.first['cnt'] as int? ?? 0;
  }

  /// Top diagnoses
  static Future<List<Map<String, dynamic>>> topDiagnoses(String fromDate, String toDate, {int limit = 20}) async {
    final db = await _db.database;
    return await db.rawQuery('''
      SELECT diagnosis, COUNT(*) as cnt
      FROM visits
      WHERE is_deleted = 0 AND DATE(date) BETWEEN ? AND ? AND diagnosis != ''
      GROUP BY diagnosis
      ORDER BY cnt DESC
      LIMIT ?
    ''', [fromDate, toDate, limit]);
  }

  /// Top prescribed medicines
  static Future<List<Map<String, dynamic>>> topMedicines(String fromDate, String toDate, {int limit = 20}) async {
    final db = await _db.database;
    return await db.rawQuery('''
      SELECT m.medicine_name, COUNT(*) as cnt
      FROM medicines m
      INNER JOIN visits v ON m.visit_id = v.visit_id
      WHERE v.is_deleted = 0 AND m.is_deleted = 0 AND DATE(v.date) BETWEEN ? AND ?
      GROUP BY m.medicine_name
      ORDER BY cnt DESC
      LIMIT ?
    ''', [fromDate, toDate, limit]);
  }

  /// Revenue by day
  static Future<List<Map<String, dynamic>>> revenueByDay(String fromDate, String toDate) async {
    final db = await _db.database;
    return await db.rawQuery('''
      SELECT invoice_date, SUM(total_amount) as revenue, COUNT(*) as invoice_count
      FROM invoices
      WHERE is_deleted = 0 AND invoice_date BETWEEN ? AND ?
      GROUP BY invoice_date
      ORDER BY invoice_date ASC
    ''', [fromDate, toDate]);
  }

  /// Total revenue in range
  static Future<double> totalRevenue(String fromDate, String toDate) async {
    final db = await _db.database;
    final result = await db.rawQuery('''
      SELECT COALESCE(SUM(total_amount), 0) as total
      FROM invoices
      WHERE is_deleted = 0 AND invoice_date BETWEEN ? AND ?
    ''', [fromDate, toDate]);
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  /// Follow-up due list
  static Future<List<Map<String, dynamic>>> followUpDueList() async {
    final db = await _db.database;
    return await db.rawQuery('''
      SELECT a.*, p.name as patient_name, p.phone as patient_phone
      FROM appointments a
      INNER JOIN patients p ON a.patient_id = p.patient_id
      WHERE a.is_deleted = 0 AND p.is_deleted = 0
        AND a.follow_up_from_visit_id IS NOT NULL
        AND a.status IN ('booked', 'arrived')
        AND a.appointment_date >= DATE('now')
      ORDER BY a.appointment_date ASC, a.appointment_time ASC
    ''');
  }

  /// Appointment completion / no-show summary
  static Future<Map<String, int>> appointmentSummary(String fromDate, String toDate) async {
    final db = await _db.database;
    final result = await db.rawQuery('''
      SELECT status, COUNT(*) as cnt
      FROM appointments
      WHERE is_deleted = 0 AND appointment_date BETWEEN ? AND ?
      GROUP BY status
    ''', [fromDate, toDate]);

    final map = <String, int>{
      'booked': 0, 'arrived': 0, 'in_consultation': 0,
      'completed': 0, 'cancelled': 0, 'no_show': 0,
    };
    for (var row in result) {
      map[row['status'] as String] = row['cnt'] as int;
    }
    map['total'] = map.values.fold(0, (a, b) => a + b);
    return map;
  }
}
