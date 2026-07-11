import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the `/ambulances` fleet-management admin endpoints.
class FleetService {
  FleetService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<Ambulance>> list() async {
    final res = await _client.get('/ambulances');
    if (res != null && res['items'] != null) {
      return (res['items'] as List).map((e) => Ambulance.fromMap(e)).toList();
    }
    return const [];
  }

  Future<void> register({
    required String registrationNumber,
    required String vehicleType,
    required String driverName,
    required String driverPhone,
    required double baseFare,
    required double perKmRate,
  }) async {
    await _client.post('/ambulances', {
      'registration_number': registrationNumber,
      'vehicle_type': vehicleType,
      'driver_name': driverName,
      'driver_phone': driverPhone,
      'base_fare': baseFare,
      'per_km_rate': perKmRate,
    });
  }

  Future<void> setStatus(String ambulanceId, String status) async {
    await _client.patch('/ambulances/$ambulanceId/status', {'status': status});
  }
}
