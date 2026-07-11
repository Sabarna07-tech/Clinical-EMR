import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/dispatch_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('DispatchService', () {
    test('listRequests() parses ambulance requests', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/admin/ambulance-requests');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'r1',
                'status': 'requested',
                'pickup_address': 'AB Block',
                'contact_phone': '9800000000',
              },
            ],
          }),
          200,
        );
      });
      final service = DispatchService(client: AdminApiClient(client: client));

      final requests = await service.listRequests();

      expect(requests, hasLength(1));
      expect(requests.first.pickupAddress, 'AB Block');
    });

    test('listFleet() parses ambulances', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/admin/ambulances');
        return http.Response(
          jsonEncode({
            'items': [
              {'id': 'a1', 'registration_number': 'WB01AB1234'},
            ],
          }),
          200,
        );
      });
      final service = DispatchService(client: AdminApiClient(client: client));

      final fleet = await service.listFleet();

      expect(fleet, hasLength(1));
    });

    test('assign() PATCHes the non-admin ambulance-request assign endpoint', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final service = DispatchService(client: AdminApiClient(client: client));

      await service.assign('r1', 'a1');

      expect(captured!.method, 'PATCH');
      expect(captured!.url.path, '/v1/ambulance/requests/r1/assign');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['ambulance_id'], 'a1');
    });

    test('advanceStatus() PATCHes the non-admin status endpoint', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final service = DispatchService(client: AdminApiClient(client: client));

      await service.advanceStatus('r1', 'dispatched');

      expect(captured!.url.path, '/v1/ambulance/requests/r1/status');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['status'], 'dispatched');
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = DispatchService(client: AdminApiClient(client: client));

      expect(service.listRequests(), throwsA(isA<Exception>()));
    });
  });
}
