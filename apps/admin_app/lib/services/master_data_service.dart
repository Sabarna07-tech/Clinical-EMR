import '../core/api_client.dart';

class MasterDataCatalog {
  const MasterDataCatalog({required this.services, required this.tariffs});

  final List<Map<String, dynamic>> services;
  final List<Map<String, dynamic>> tariffs;
}

/// Typed access to the `/master-data/services` and `/master-data/tariffs`
/// admin endpoints.
class MasterDataService {
  MasterDataService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  List<Map<String, dynamic>> _itemsOf(dynamic res) {
    if (res is Map && res['items'] is List) {
      return (res['items'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  Future<MasterDataCatalog> loadAll() async {
    final results = await Future.wait([
      _client.get('/master-data/services?size=100'),
      _client.get('/master-data/tariffs?size=100'),
    ]);
    return MasterDataCatalog(
      services: _itemsOf(results[0]),
      tariffs: _itemsOf(results[1]),
    );
  }

  Future<void> addService({
    required String name,
    required String code,
    required double defaultPrice,
    required String orgId,
  }) async {
    await _client.post('/master-data/services', {
      'name': name,
      'code': code,
      'default_price': defaultPrice,
      'org_id': orgId,
    });
  }

  Future<void> addTariff({
    required String name,
    required double price,
    required String serviceId,
    required String orgId,
  }) async {
    await _client.post('/master-data/tariffs', {
      'name': name,
      'price': price,
      'service_id': serviceId,
      'org_id': orgId,
      'effective_from': DateTime.now().toIso8601String().substring(0, 10),
    });
  }
}
