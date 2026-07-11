import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/role_templates_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('RoleTemplatesService', () {
    test('list() parses role templates from the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/admin/role-templates');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'rt1',
                'org_id': 'o1',
                'name': 'Front Desk',
                'permissions': {'can_manage_appointments': true},
                'is_system': false,
              },
            ],
          }),
          200,
        );
      });
      final service = RoleTemplatesService(client: AdminApiClient(client: client));

      final roles = await service.list();

      expect(roles, hasLength(1));
      expect(roles.first.name, 'Front Desk');
      expect(roles.first.permissions['can_manage_appointments'], isTrue);
    });

    test('create() posts name, org id and permissions', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = RoleTemplatesService(client: AdminApiClient(client: client));

      await service.create(
        name: 'Front Desk',
        orgId: 'org-1',
        permissions: {'can_manage_appointments': true},
      );

      expect(captured!.method, 'POST');
      expect(captured!.url.path, '/v1/admin/role-templates');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['name'], 'Front Desk');
      expect(body['org_id'], 'org-1');
      expect(body['permissions'], {'can_manage_appointments': true});
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = RoleTemplatesService(client: AdminApiClient(client: client));

      expect(service.list(), throwsA(isA<Exception>()));
    });
  });
}
