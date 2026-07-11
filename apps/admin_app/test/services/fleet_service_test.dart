import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/fleet_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('FleetService', () {
    test('list() parses ambulances from the response', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/admin/ambulances');
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'a1',
                'registration_number': 'WB01AB1234',
                'vehicle_type': 'ALS',
                'status': 'available',
              },
            ],
          }),
          200,
        );
      });
      final service = FleetService(client: AdminApiClient(client: client));

      final fleet = await service.list();

      expect(fleet, hasLength(1));
      expect(fleet.first.registrationNumber, 'WB01AB1234');
    });

    test('register() posts the ambulance details to /ambulances', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = FleetService(client: AdminApiClient(client: client));

      await service.register(
        registrationNumber: 'WB01AB1234',
        vehicleType: 'ALS',
        driverName: 'Ravi',
        driverPhone: '9800000000',
        baseFare: 500,
        perKmRate: 15,
      );

      expect(captured!.method, 'POST');
      expect(captured!.url.path, '/v1/admin/ambulances');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['registration_number'], 'WB01AB1234');
      expect(body['vehicle_type'], 'ALS');
      expect(body['base_fare'], 500);
      expect(body['per_km_rate'], 15);
    });

    test('setStatus() patches the ambulance status', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final service = FleetService(client: AdminApiClient(client: client));

      await service.setStatus('a1', 'maintenance');

      expect(captured!.method, 'PATCH');
      expect(captured!.url.path, '/v1/admin/ambulances/a1/status');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['status'], 'maintenance');
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = FleetService(client: AdminApiClient(client: client));

      expect(service.list(), throwsA(isA<Exception>()));
    });
  });
}
