import '../core/api_client.dart';

/// Overview counts + recent activity for [DashboardScreen].
class DashboardMetrics {
  const DashboardMetrics({
    required this.branchCount,
    required this.departmentCount,
    required this.roomCount,
    required this.inviteCount,
    required this.pendingInviteCount,
    required this.recentAccessLogs,
  });

  final int branchCount;
  final int departmentCount;
  final int roomCount;
  final int inviteCount;
  final int pendingInviteCount;
  final List<Map<String, dynamic>> recentAccessLogs;
}

class DashboardMetricsService {
  DashboardMetricsService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  int _totalOf(dynamic res) {
    if (res is Map && res['total'] is int) return res['total'] as int;
    return 0;
  }

  Future<DashboardMetrics> loadMetrics() async {
    final results = await Future.wait([
      _client.get('/branches?size=1'),
      _client.get('/departments?size=1'),
      _client.get('/rooms?size=1'),
      _client.get('/invites?size=100'),
      _client.get('/compliance/access-logs?size=5'),
    ]);

    final invitesRes = results[3];
    final inviteItems = (invitesRes is Map && invitesRes['items'] is List)
        ? (invitesRes['items'] as List)
        : const [];

    final logsRes = results[4];
    final logItems = (logsRes is Map && logsRes['items'] is List)
        ? (logsRes['items'] as List)
        : const [];

    return DashboardMetrics(
      branchCount: _totalOf(results[0]),
      departmentCount: _totalOf(results[1]),
      roomCount: _totalOf(results[2]),
      inviteCount: _totalOf(results[3]),
      pendingInviteCount: inviteItems
          .whereType<Map>()
          .where((item) => item['status'] == 'pending')
          .length,
      recentAccessLogs: logItems
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(),
    );
  }
}
