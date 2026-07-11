import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/compliance_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('ComplianceService', () {
    test('loadAccessLogs() requests the given page and size', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/admin/compliance/access-logs');
        expect(request.url.queryParameters['page'], '2');
        expect(request.url.queryParameters['size'], '25');
        return http.Response(
          jsonEncode({
            'total': 40,
            'items': [
              {'action': 'view', 'resource_type': 'patient', 'staff_id': 's1'},
            ],
          }),
          200,
        );
      });
      final service = ComplianceService(client: AdminApiClient(client: client));

      final page = await service.loadAccessLogs(page: 2, size: 25);

      expect(page.total, 40);
      expect(page.items, hasLength(1));
      expect(page.items.first['action'], 'view');
    });

    test('returns an empty page when the response is not a map', () async {
      final client = MockClient(
        (request) async => http.Response(jsonEncode([]), 200),
      );
      final service = ComplianceService(client: AdminApiClient(client: client));

      final page = await service.loadAccessLogs(page: 1, size: 25);

      expect(page.total, 0);
      expect(page.items, isEmpty);
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = ComplianceService(client: AdminApiClient(client: client));

      expect(service.loadAccessLogs(page: 1, size: 25), throwsA(isA<Exception>()));
    });
  });
}
