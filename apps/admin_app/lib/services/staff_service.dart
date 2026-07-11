import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the `/invites` (staff invite) admin endpoints.
class StaffService {
  StaffService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<StaffInvite>> listInvites() async {
    final res = await _client.get('/invites');
    final items = res != null ? res['items'] as List? : null;
    if (items == null) return const [];
    return items.map((e) => StaffInvite.fromMap(e)).toList();
  }

  Future<void> inviteStaff({
    required String phone,
    required String role,
    required String orgId,
  }) async {
    await _client.post('/invites', {
      'phone': phone,
      'role': role,
      'org_id': orgId,
    });
  }
}
