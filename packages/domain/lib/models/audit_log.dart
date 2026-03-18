class AuditLog {
  final String? id;
  final String entityType;
  final String entityId;
  final String action; // create, update, delete, restore, print, export
  final String timestamp;
  final String summary;

  AuditLog({
    this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.timestamp,
    required this.summary,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'entity_type': entityType,
      'entity_id': entityId,
      'action': action,
      'timestamp': timestamp,
      'summary': summary,
    };
  }

  factory AuditLog.fromMap(Map<String, dynamic> map) {
    return AuditLog(
      id: map['id'],
      entityType: map['entity_type'],
      entityId: map['entity_id'],
      action: map['action'],
      timestamp: map['timestamp'],
      summary: map['summary'] ?? '',
    );
  }

  String get actionIcon {
    switch (action) {
      case 'create': return '➕';
      case 'update': return '✏️';
      case 'delete': return '🗑️';
      case 'restore': return '♻️';
      case 'print': return '🖨️';
      case 'export': return '📤';
      default: return '📋';
    }
  }
}


