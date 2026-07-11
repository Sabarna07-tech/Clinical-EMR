import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/branches_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('BranchesService', () {
    test('list() parses branches from the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/admin/branches');
        return http.Response(
          jsonEncode({
            'items': [
              {'id': 'b1', 'org_id': 'o1', 'name': 'Main Branch', 'is_active': true},
            ],
            'total': 1,
          }),
          200,
        );
      });
      final service = BranchesService(client: AdminApiClient(client: client));

      final branches = await service.list();

      expect(branches, hasLength(1));
      expect(branches.first.id, 'b1');
      expect(branches.first.name, 'Main Branch');
    });

    test('list() returns an empty list when there are no items', () async {
      final client = MockClient(
        (request) async => http.Response(jsonEncode({'total': 0}), 200),
      );
      final service = BranchesService(client: AdminApiClient(client: client));

      expect(await service.list(), isEmpty);
    });

    test('create() posts the name and org id to /branches', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = BranchesService(client: AdminApiClient(client: client));

      await service.create(name: 'New Branch', orgId: 'org-1');

      expect(captured!.method, 'POST');
      expect(captured!.url.path, '/v1/admin/branches');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['name'], 'New Branch');
      expect(body['org_id'], 'org-1');
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = BranchesService(client: AdminApiClient(client: client));

      expect(service.list(), throwsA(isA<Exception>()));
    });
  });
}
