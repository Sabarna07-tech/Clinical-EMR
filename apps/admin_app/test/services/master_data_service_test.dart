import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/services/master_data_service.dart';

void main() {
  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  group('MasterDataService', () {
    test('loadAll() fetches services and tariffs in parallel', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/v1/admin/master-data/services') {
          return http.Response(
            jsonEncode({
              'items': [
                {'name': 'CBC', 'code': 'LAB01', 'default_price': 300},
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/v1/admin/master-data/tariffs') {
          return http.Response(
            jsonEncode({
              'items': [
                {'name': 'Standard', 'price': 300},
              ],
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final service = MasterDataService(client: AdminApiClient(client: client));

      final catalog = await service.loadAll();

      expect(catalog.services, hasLength(1));
      expect(catalog.services.first['name'], 'CBC');
      expect(catalog.tariffs, hasLength(1));
      expect(catalog.tariffs.first['name'], 'Standard');
    });

    test('addService() posts the service fields', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = MasterDataService(client: AdminApiClient(client: client));

      await service.addService(
        name: 'CBC',
        code: 'LAB01',
        defaultPrice: 300,
        orgId: 'org-1',
      );

      expect(captured!.url.path, '/v1/admin/master-data/services');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['name'], 'CBC');
      expect(body['code'], 'LAB01');
      expect(body['default_price'], 300);
    });

    test('addTariff() posts the tariff fields plus effective_from', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 201);
      });
      final service = MasterDataService(client: AdminApiClient(client: client));

      await service.addTariff(
        name: 'Standard',
        price: 300,
        serviceId: 'svc-1',
        orgId: 'org-1',
      );

      expect(captured!.url.path, '/v1/admin/master-data/tariffs');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['name'], 'Standard');
      expect(body['service_id'], 'svc-1');
      expect(body['effective_from'], isNotEmpty);
    });

    test('propagates an error on a non-2xx response', () async {
      final client = MockClient(
        (request) async => http.Response('Server error', 500),
      );
      final service = MasterDataService(client: AdminApiClient(client: client));

      expect(service.loadAll(), throwsA(isA<Exception>()));
    });
  });
}
