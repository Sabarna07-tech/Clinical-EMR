import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/staff_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('StaffService', () {
    test('listInvites() parses invites from the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/admin/invites');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'i1',
                'org_id': 'o1',
                'role': 'Doctor',
                'phone': '9876543210',
                'status': 'pending',
              },
            ],
          }),
          200,
        );
      });
      final service = StaffService(client: AdminApiClient(client: client));

      final invites = await service.listInvites();

      expect(invites, hasLength(1));
      expect(invites.first.phone, '9876543210');
      expect(invites.first.status, 'pending');
    });

    test('inviteStaff() posts phone, role and org id to /invites', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = StaffService(client: AdminApiClient(client: client));

      await service.inviteStaff(
        phone: '9876543210',
        role: 'Doctor',
        orgId: 'org-1',
      );

      expect(captured!.method, 'POST');
      expect(captured!.url.path, '/v1/admin/invites');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['phone'], '9876543210');
      expect(body['role'], 'Doctor');
      expect(body['org_id'], 'org-1');
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = StaffService(client: AdminApiClient(client: client));

      expect(service.listInvites(), throwsA(isA<Exception>()));
    });
  });
}
