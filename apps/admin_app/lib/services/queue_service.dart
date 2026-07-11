import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the OPD queue/token endpoints (`/v1/queue`).
class QueueService {
  QueueService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<QueueNowServing> nowServing({String? doctorId}) async {
    final query = doctorId != null ? '?doctor_id=$doctorId' : '';
    final res = await _client.getV1('/queue/now-serving$query');
    return QueueNowServing.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<List<QueueToken>> listTokens({String? doctorId, String? status}) async {
    final params = <String, String>{};
    if (doctorId != null) params['doctor_id'] = doctorId;
    if (status != null) params['status'] = status;
    final query = params.isEmpty
        ? ''
        : '?${params.entries.map((e) => '${e.key}=${e.value}').join('&')}';
    final res = await _client.getV1('/queue/tokens$query');
    return ((res as List?) ?? const [])
        .map((e) => QueueToken.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<QueueToken> issueToken({
    String? doctorId,
    String? patientId,
    String? patientName,
    String? appointmentId,
    String priority = 'normal',
    String? notes,
  }) async {
    final res = await _client.postV1('/queue/tokens', {
      'doctor_id': ?doctorId,
      'patient_id': ?patientId,
      'patient_name': ?patientName,
      'appointment_id': ?appointmentId,
      'priority': priority,
      'notes': ?notes,
    });
    return QueueToken.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<QueueToken> callNext(String tokenId) async {
    final res = await _client.patchV1('/queue/tokens/$tokenId/call', const {});
    return QueueToken.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<QueueToken> updateStatus(String tokenId, String status, {String? visitId}) async {
    final res = await _client.patchV1('/queue/tokens/$tokenId/status', {
      'status': status,
      'visit_id': ?visitId,
    });
    return QueueToken.fromMap(Map<String, dynamic>.from(res as Map));
  }
}
