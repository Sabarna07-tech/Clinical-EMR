import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the `/role-templates` admin endpoints.
class RoleTemplatesService {
  RoleTemplatesService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<RoleTemplate>> list() async {
    final res = await _client.get('/role-templates');
    if (res != null && res['items'] != null) {
      return (res['items'] as List).map((e) => RoleTemplate.fromMap(e)).toList();
    }
    return const [];
  }

  Future<void> create({
    required String name,
    required String orgId,
    required Map<String, dynamic> permissions,
  }) async {
    await _client.post('/role-templates', {
      'name': name,
      'org_id': orgId,
      'permissions': permissions,
    });
  }
}
