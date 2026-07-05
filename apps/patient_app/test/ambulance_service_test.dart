import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patient_app/services/api_ambulance_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
    FlutterSecureStorage.setMockInitialValues({'jwt_token': 'test-token'});
  });

  group('ApiAmbulanceService', () {
    test('getTypes parses vehicle types', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/v1/ambulance/types');
        return http.Response(
          jsonEncode([
            {
              'type': 'BLS',
              'label': 'Basic Life Support',
              'base_fare': 500,
              'per_km_rate': 15,
              'available_count': 2,
            },
            {
              'type': 'ALS',
              'label': 'Advanced Life Support',
              'base_fare': 1500,
              'per_km_rate': 30,
              'available_count': 1,
            },
          ]),
          200,
        );
      });
      final service = ApiAmbulanceService(client: client);
      final types = await service.getTypes();
      expect(types, hasLength(2));
      expect(types.first.type, 'BLS');
      expect(types.first.availableCount, 2);
      expect(types[1].baseFare, 1500);
    });

    test('estimateFare posts vehicle_type + coords and parses fare', () async {
      Map<String, dynamic>? sentBody;
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/ambulance/estimate');
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'vehicle_type': 'BLS',
            'base_fare': 500,
            'per_km_rate': 15,
            'distance_km': 10,
            'estimated_fare': 650,
          }),
          200,
        );
      });
      final service = ApiAmbulanceService(client: client);
      final estimate = await service.estimateFare(
        vehicleType: 'BLS',
        pickupLat: 22.58,
        pickupLng: 88.41,
        destinationLat: 22.60,
        destinationLng: 88.36,
      );
      expect(sentBody?['vehicle_type'], 'BLS');
      expect(sentBody?['pickup_lat'], 22.58);
      expect(estimate?.estimatedFare, 650);
    });

    test('createRequest posts booking payload and parses request', () async {
      Map<String, dynamic>? sentBody;
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/v1/ambulance/requests');
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'req-1',
            'status': 'requested',
            'vehicle_type': 'BLS',
            'request_type': 'emergency',
            'pickup_address': 'AB Block',
            'contact_phone': '9800000000',
            'estimated_fare': 650,
            'requested_at': '2026-07-06T10:00:00Z',
          }),
          201,
        );
      });
      final service = ApiAmbulanceService(client: client);
      final req = await service.createRequest(
        vehicleType: 'BLS',
        requestType: 'emergency',
        pickupAddress: 'AB Block',
        contactPhone: '9800000000',
      );
      expect(sentBody?['pickup_address'], 'AB Block');
      // Optional null fields are omitted by the null-aware map elements.
      expect(sentBody!.containsKey('scheduled_at'), isFalse);
      expect(req?.id, 'req-1');
      expect(req?.status, 'requested');
      expect(req?.estimatedFare, 650);
    });

    test('cancelRequest sends reason', () async {
      Map<String, dynamic>? sentBody;
      final client = MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/v1/ambulance/requests/req-1/cancel');
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'req-1',
            'status': 'cancelled',
            'pickup_address': 'AB Block',
            'contact_phone': '9800000000',
            'cancellation_reason': 'changed mind',
          }),
          200,
        );
      });
      final service = ApiAmbulanceService(client: client);
      final req = await service.cancelRequest('req-1', 'changed mind');
      expect(sentBody?['reason'], 'changed mind');
      expect(req?.status, 'cancelled');
    });

    test('track parses live location + driver', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/ambulance/requests/req-1/track');
        return http.Response(
          jsonEncode({
            'request_id': 'req-1',
            'status': 'en_route_to_pickup',
            'lat': 22.59,
            'lng': 88.42,
            'eta_minutes': 8,
            'driver_name': 'Ravi',
            'driver_phone': '9800000000',
          }),
          200,
        );
      });
      final service = ApiAmbulanceService(client: client);
      final tracking = await service.track('req-1');
      expect(tracking?.status, 'en_route_to_pickup');
      expect(tracking?.driverName, 'Ravi');
      expect(tracking?.etaMinutes, 8);
    });

    test('non-2xx responses degrade gracefully', () async {
      final client = MockClient((request) async => http.Response('nope', 500));
      final service = ApiAmbulanceService(client: client);
      expect(await service.getTypes(), isEmpty);
      expect(await service.track('x'), isNull);
    });
  });
}
