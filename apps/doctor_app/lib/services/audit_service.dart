import '../services/database_helper.dart';

class AuditService {
  static Future<void> logAction({
    required String entityType,
    required int entityId,
    required String action,
    required String summary,
  }) async {
    await DatabaseHelper.instance.insertAuditLog(
      entityType: entityType,
      entityId: entityId,
      action: action,
      summary: summary,
    );
  }

  static Future<void> logCreate(String type, int id, String summary) =>
      logAction(entityType: type, entityId: id, action: 'create', summary: summary);

  static Future<void> logUpdate(String type, int id, String summary) =>
      logAction(entityType: type, entityId: id, action: 'update', summary: summary);

  static Future<void> logDelete(String type, int id, String summary) =>
      logAction(entityType: type, entityId: id, action: 'delete', summary: summary);

  static Future<void> logRestore(String type, int id, String summary) =>
      logAction(entityType: type, entityId: id, action: 'restore', summary: summary);

  static Future<void> logPrint(String type, int id, String summary) =>
      logAction(entityType: type, entityId: id, action: 'print', summary: summary);

  static Future<void> logExport(String type, int id, String summary) =>
      logAction(entityType: type, entityId: id, action: 'export', summary: summary);
}
