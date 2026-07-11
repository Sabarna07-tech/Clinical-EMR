import 'package:clinic_domain/clinic_domain.dart';

import '../core/api_client.dart';

/// Typed access to the `/departments` admin endpoints.
///
/// Shared by [DepartmentsScreen] and [FacilitiesScreen] — the latter manages
/// the same department records under a different screen title (a pre-existing
/// duplication, not introduced by this extraction; see docs/TEST_COVERAGE.md).
class DepartmentsService {
  DepartmentsService({AdminApiClient? client})
    : _client = client ?? AdminApiClient();

  final AdminApiClient _client;

  Future<List<Department>> list() async {
    final res = await _client.get('/departments');
    if (res != null && res['items'] != null) {
      return (res['items'] as List).map((e) => Department.fromMap(e)).toList();
    }
    return const [];
  }

  /// [code] and [orgId] are both optional because the two screens that
  /// create a department today send different (non-overlapping) fields.
  Future<void> create({
    required String name,
    required String branchId,
    String? code,
    String? orgId,
  }) async {
    await _client.post('/departments', {
      'name': name,
      'branch_id': branchId,
      'code': ?code,
      'org_id': ?orgId,
    });
  }

  Future<void> setActive(String departmentId, bool isActive) async {
    await _client.patch('/departments/$departmentId', {'is_active': isActive});
  }
}
