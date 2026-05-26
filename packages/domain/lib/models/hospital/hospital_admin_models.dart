class HospitalOrganization {
  final String id;
  final String name;
  final bool isActive;
  final String? createdAt;
  final String? updatedAt;

  HospitalOrganization({
    required this.id,
    required this.name,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory HospitalOrganization.fromMap(Map<String, dynamic> map) {
    return HospitalOrganization(
      id: map['id'],
      name: map['name'],
      isActive: map['is_active'] ?? true,
      createdAt: map['created_at'],
      updatedAt: map['updated_at'],
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'is_active': isActive,
      };
}

class Branch {
  final String id;
  final String orgId;
  final String? clinicId;
  final String name;
  final bool isActive;

  Branch({
    required this.id,
    required this.orgId,
    this.clinicId,
    required this.name,
    this.isActive = true,
  });

  factory Branch.fromMap(Map<String, dynamic> map) {
    return Branch(
      id: map['id'],
      orgId: map['org_id'],
      clinicId: map['clinic_id'],
      name: map['name'],
      isActive: map['is_active'] ?? true,
    );
  }
}

class Department {
  final String id;
  final String orgId;
  final String branchId;
  final String name;
  final String? code;
  final bool isActive;

  Department({
    required this.id,
    required this.orgId,
    required this.branchId,
    required this.name,
    this.code,
    this.isActive = true,
  });

  factory Department.fromMap(Map<String, dynamic> map) {
    return Department(
      id: map['id'],
      orgId: map['org_id'],
      branchId: map['branch_id'],
      name: map['name'],
      code: map['code'],
      isActive: map['is_active'] ?? true,
    );
  }
}

class Room {
  final String id;
  final String branchId;
  final String name;
  final String? roomType;
  final int capacity;

  Room({
    required this.id,
    required this.branchId,
    required this.name,
    this.roomType,
    this.capacity = 1,
  });

  factory Room.fromMap(Map<String, dynamic> map) {
    return Room(
      id: map['id'],
      branchId: map['branch_id'],
      name: map['name'],
      roomType: map['room_type'],
      capacity: map['capacity'] ?? 1,
    );
  }
}

class Counter {
  final String id;
  final String branchId;
  final String name;
  final String? counterType;

  Counter({
    required this.id,
    required this.branchId,
    required this.name,
    this.counterType,
  });

  factory Counter.fromMap(Map<String, dynamic> map) {
    return Counter(
      id: map['id'],
      branchId: map['branch_id'],
      name: map['name'],
      counterType: map['counter_type'],
    );
  }
}

class RoleTemplate {
  final String id;
  final String orgId;
  final String name;
  final Map<String, dynamic> permissions;
  final bool isSystem;

  RoleTemplate({
    required this.id,
    required this.orgId,
    required this.name,
    required this.permissions,
    this.isSystem = false,
  });

  factory RoleTemplate.fromMap(Map<String, dynamic> map) {
    return RoleTemplate(
      id: map['id'],
      orgId: map['org_id'],
      name: map['name'],
      permissions: map['permissions'] ?? {},
      isSystem: map['is_system'] ?? false,
    );
  }
}

class StaffInvite {
  final String id;
  final String orgId;
  final String? branchId;
  final String role;
  final String phone;
  final String status;

  StaffInvite({
    required this.id,
    required this.orgId,
    this.branchId,
    required this.role,
    required this.phone,
    required this.status,
  });

  factory StaffInvite.fromMap(Map<String, dynamic> map) {
    return StaffInvite(
      id: map['id'],
      orgId: map['org_id'],
      branchId: map['branch_id'],
      role: map['role'],
      phone: map['phone'],
      status: map['status'],
    );
  }
}

class AccessLog {
  final String id;
  final String orgId;
  final String staffId;
  final String resourceType;
  final String action;
  final String createdAt;

  AccessLog({
    required this.id,
    required this.orgId,
    required this.staffId,
    required this.resourceType,
    required this.action,
    required this.createdAt,
  });

  factory AccessLog.fromMap(Map<String, dynamic> map) {
    return AccessLog(
      id: map['id'],
      orgId: map['org_id'],
      staffId: map['staff_id'],
      resourceType: map['resource_type'],
      action: map['action'],
      createdAt: map['created_at'],
    );
  }
}

class PaginatedResponse<T> {
  final List<T> items;
  final int total;
  final int page;
  final int size;

  PaginatedResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
  });

  factory PaginatedResponse.fromMap(Map<String, dynamic> map, T Function(Map<String, dynamic>) fromMap) {
    return PaginatedResponse<T>(
      items: (map['items'] as List<dynamic>? ?? []).map((e) => fromMap(e as Map<String, dynamic>)).toList(),
      total: map['total'] ?? 0,
      page: map['page'] ?? 1,
      size: map['size'] ?? 20,
    );
  }
}
