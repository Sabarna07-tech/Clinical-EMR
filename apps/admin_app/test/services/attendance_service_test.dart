import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/attendance_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('AttendanceService', () {
    test('loadAll() fetches attendance and shifts in parallel', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/v1/admin/attendance') {
          return http.Response(
            jsonEncode({
              'items': [
                {'staff_id': 's1', 'status': 'present'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/v1/admin/shifts') {
          return http.Response(
            jsonEncode({
              'items': [
                {'name': 'Morning', 'staff_id': 's1'},
              ],
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final service = AttendanceService(client: AdminApiClient(client: client));

      final data = await service.loadAll();

      expect(data.attendance, hasLength(1));
      expect(data.attendance.first['status'], 'present');
      expect(data.shifts, hasLength(1));
      expect(data.shifts.first['name'], 'Morning');
    });

    test('propagates an error when either call fails', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = AttendanceService(client: AdminApiClient(client: client));

      expect(service.loadAll(), throwsA(isA<Exception>()));
    });
  });
}
