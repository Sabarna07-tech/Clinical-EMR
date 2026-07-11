import '../core/api_client.dart';

class AttendanceData {
  const AttendanceData({required this.attendance, required this.shifts});

  final List<Map<String, dynamic>> attendance;
  final List<Map<String, dynamic>> shifts;
}

/// Typed access to the `/attendance` and `/shifts` admin endpoints.
class AttendanceService {
  AttendanceService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  List<Map<String, dynamic>> _itemsOf(dynamic res) {
    if (res is Map && res['items'] is List) {
      return (res['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<AttendanceData> loadAll() async {
    final results = await Future.wait([
      _client.get('/attendance?size=100'),
      _client.get('/shifts?size=100'),
    ]);
    return AttendanceData(
      attendance: _itemsOf(results[0]),
      shifts: _itemsOf(results[1]),
    );
  }
}
