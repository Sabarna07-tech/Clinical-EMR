import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/departments_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('DepartmentsService', () {
    test('list() parses departments from the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/admin/departments');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'd1',
                'org_id': 'o1',
                'branch_id': 'b1',
                'name': 'Cardiology',
                'code': 'CARD',
                'is_active': true,
              },
            ],
          }),
          200,
        );
      });
      final service = DepartmentsService(client: AdminApiClient(client: client));

      final departments = await service.list();

      expect(departments, hasLength(1));
      expect(departments.first.name, 'Cardiology');
      expect(departments.first.code, 'CARD');
    });

    test('create() sends only the fields it is given (code, no org id)', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = DepartmentsService(client: AdminApiClient(client: client));

      await service.create(name: 'Cardiology', branchId: 'b1', code: 'CARD');

      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['name'], 'Cardiology');
      expect(body['branch_id'], 'b1');
      expect(body['code'], 'CARD');
      expect(body.containsKey('org_id'), isFalse);
    });

    test('create() sends only the fields it is given (org id, no code)', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = DepartmentsService(client: AdminApiClient(client: client));

      await service.create(name: 'Cardiology', branchId: 'b1', orgId: 'o1');

      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['org_id'], 'o1');
      expect(body.containsKey('code'), isFalse);
    });

    test('setActive() patches is_active on the department', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final service = DepartmentsService(client: AdminApiClient(client: client));

      await service.setActive('d1', false);

      expect(captured!.method, 'PATCH');
      expect(captured!.url.path, '/v1/admin/departments/d1');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['is_active'], isFalse);
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = DepartmentsService(client: AdminApiClient(client: client));

      expect(service.list(), throwsA(isA<Exception>()));
    });
  });
}
