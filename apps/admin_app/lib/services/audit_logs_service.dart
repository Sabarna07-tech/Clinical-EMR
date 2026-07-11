import '../core/api_client.dart';

/// Typed access to the non-admin `/audit-logs` endpoint (audit trail across
/// all entity types, not just admin-domain resources).
class AuditLogsService {
  AuditLogsService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<Map<String, dynamic>>> list({String entityFilter = 'all'}) async {
    final filter = entityFilter == 'all' ? '' : '&entity_type=$entityFilter';
    final res = await _client.getV1('/audit-logs/?limit=100$filter');
    if (res is List) {
      return res
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return const [];
  }
}
