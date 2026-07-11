import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/dashboard_metrics_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('DashboardMetricsService', () {
    test('loadMetrics() aggregates counts and pending invites/logs', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/v1/admin/branches') {
          return http.Response(jsonEncode({'total': 3}), 200);
        }
        if (request.url.path == '/v1/admin/departments') {
          return http.Response(jsonEncode({'total': 5}), 200);
        }
        if (request.url.path == '/v1/admin/rooms') {
          return http.Response(jsonEncode({'total': 12}), 200);
        }
        if (request.url.path == '/v1/admin/invites') {
          return http.Response(
            jsonEncode({
              'total': 2,
              'items': [
                {'status': 'pending'},
                {'status': 'accepted'},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/v1/admin/compliance/access-logs') {
          return http.Response(
            jsonEncode({
              'items': [
                {'action': 'view', 'resource_type': 'patient', 'staff_id': 's1'},
              ],
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final service = DashboardMetricsService(client: AdminApiClient(client: client));

      final metrics = await service.loadMetrics();

      expect(metrics.branchCount, 3);
      expect(metrics.departmentCount, 5);
      expect(metrics.roomCount, 12);
      expect(metrics.inviteCount, 2);
      expect(metrics.pendingInviteCount, 1);
      expect(metrics.recentAccessLogs, hasLength(1));
      expect(metrics.recentAccessLogs.first['action'], 'view');
    });

    test('propagates an error when any of the parallel calls fails', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = DashboardMetricsService(client: AdminApiClient(client: client));

      expect(service.loadMetrics(), throwsA(isA<Exception>()));
    });
  });
}
