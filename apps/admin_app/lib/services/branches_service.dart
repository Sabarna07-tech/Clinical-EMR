import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the `/branches` admin endpoints.
class BranchesService {
  BranchesService({AdminApiClient? client}) : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<Branch>> list() async {
    final res = await _client.get('/branches');
    final items = res != null ? res['items'] as List? : null;
    if (items == null) return const [];
    return items.map((e) => Branch.fromMap(e)).toList();
  }

  Future<void> create({required String name, required String orgId}) async {
    await _client.post('/branches', {'name': name, 'org_id': orgId});
  }
}
