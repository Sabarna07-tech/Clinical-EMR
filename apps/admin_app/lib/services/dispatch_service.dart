import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the ambulance-request dispatch admin endpoints.
class DispatchService {
  DispatchService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<AmbulanceRequest>> listRequests() async {
    final res = await _client.get('/ambulance-requests');
    return ((res?['items'] as List?) ?? const [])
        .map((e) => AmbulanceRequest.fromMap(e))
        .toList();
  }

  Future<List<Ambulance>> listFleet() async {
    final res = await _client.get('/ambulances');
    return ((res?['items'] as List?) ?? const [])
        .map((e) => Ambulance.fromMap(e))
        .toList();
  }

  Future<void> assign(String requestId, String ambulanceId) async {
    await _client.patchV1(
      '/ambulance/requests/$requestId/assign',
      {'ambulance_id': ambulanceId},
    );
  }

  Future<void> advanceStatus(String requestId, String status) async {
    await _client.patchV1(
      '/ambulance/requests/$requestId/status',
      {'status': status},
    );
  }
}
