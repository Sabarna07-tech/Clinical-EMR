import '../core/api_client.dart';

class ComplianceAccessLogsPage {
  const ComplianceAccessLogsPage({required this.total, required this.items});

  final int total;
  final List<Map<String, dynamic>> items;
}

/// Typed access to the `/compliance/access-logs` admin endpoint.
class ComplianceService {
  ComplianceService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<ComplianceAccessLogsPage> loadAccessLogs({
    required int page,
    required int size,
  }) async {
    final res = await _client.get('/compliance/access-logs?page=$page&size=$size');
    if (res is Map) {
      return ComplianceAccessLogsPage(
        total: res['total'] is int ? res['total'] as int : 0,
        items: (res['items'] as List? ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(),
      );
    }
    return const ComplianceAccessLogsPage(total: 0, items: []);
  }
}
