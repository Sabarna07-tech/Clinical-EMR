import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/audit_logs_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('AuditLogsService', () {
    test('list() hits the non-admin /audit-logs surface with no filter', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/audit-logs/');
        expect(request.url.query, 'limit=100');
        return http.Response(
          jsonEncode([
            {'action': 'create', 'entity_type': 'patient', 'staff_id': 's1'},
          ]),
          200,
        );
      });
      final service = AuditLogsService(client: AdminApiClient(client: client));

      final logs = await service.list();

      expect(logs, hasLength(1));
      expect(logs.first['entity_type'], 'patient');
    });

    test('list() appends entity_type when a filter is given', () async {
      final client = MockClient((request) async {
        expect(request.url.query, 'limit=100&entity_type=visit');
        return http.Response(jsonEncode([]), 200);
      });
      final service = AuditLogsService(client: AdminApiClient(client: client));

      await service.list(entityFilter: 'visit');
    });

    test('returns an empty list when the response is not a list', () async {
      final client = MockClient(
        (request) async => http.Response(jsonEncode({}), 200),
      );
      final service = AuditLogsService(client: AdminApiClient(client: client));

      expect(await service.list(), isEmpty);
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = AuditLogsService(client: AdminApiClient(client: client));

      expect(service.list(), throwsA(isA<Exception>()));
    });
  });
}
