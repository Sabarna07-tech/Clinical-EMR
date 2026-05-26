class StaffPermissions {
  final bool canAddPatient;
  final bool canManageAppointments;
  final bool canManageBilling;
  final bool canRecordVitals;
  final bool canManageLabTests;
  final bool canManageBranchAdmin;

  const StaffPermissions({
    this.canAddPatient = false,
    this.canManageAppointments = false,
    this.canManageBilling = false,
    this.canRecordVitals = false,
    this.canManageLabTests = false,
    this.canManageBranchAdmin = false,
  });

  Map<String, dynamic> toMap() {
    return {
      'can_add_patient': canAddPatient,
      'can_manage_appointments': canManageAppointments,
      'can_manage_billing': canManageBilling,
      'can_record_vitals': canRecordVitals,
      'can_manage_lab_tests': canManageLabTests,
      'can_manage_branch_admin': canManageBranchAdmin,
    };
  }

  factory StaffPermissions.fromMap(Map<String, dynamic> map) {
    bool asBool(dynamic value) {
      if (value is bool) return value;
      if (value is num) return value != 0;
      if (value is String) {
        final normalized = value.toLowerCase().trim();
        return normalized == 'true' || normalized == '1' || normalized == 'yes';
      }
      return false;
    }

    return StaffPermissions(
      canAddPatient: asBool(map['can_add_patient']),
      canManageAppointments: asBool(map['can_manage_appointments']),
      canManageBilling: asBool(map['can_manage_billing']),
      canRecordVitals: asBool(map['can_record_vitals']),
      canManageLabTests: asBool(map['can_manage_lab_tests']),
      canManageBranchAdmin: asBool(map['can_manage_branch_admin']),
    );
  }

  StaffPermissions copyWith({
    bool? canAddPatient,
    bool? canManageAppointments,
    bool? canManageBilling,
    bool? canRecordVitals,
    bool? canManageLabTests,
    bool? canManageBranchAdmin,
  }) {
    return StaffPermissions(
      canAddPatient: canAddPatient ?? this.canAddPatient,
      canManageAppointments:
          canManageAppointments ?? this.canManageAppointments,
      canManageBilling: canManageBilling ?? this.canManageBilling,
      canRecordVitals: canRecordVitals ?? this.canRecordVitals,
      canManageLabTests: canManageLabTests ?? this.canManageLabTests,
      canManageBranchAdmin: canManageBranchAdmin ?? this.canManageBranchAdmin,
    );
  }
}

class ClinicStaff {
  final String? id;
  final String clinicId;
  final String name;
  final String role;
  final String phone;
  final String email;
  final StaffPermissions permissions;
  final String? accessToken;

  const ClinicStaff({
    this.id,
    this.clinicId = '',
    required this.name,
    required this.role,
    required this.phone,
    required this.email,
    this.permissions = const StaffPermissions(),
    this.accessToken,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'name': name,
      'role': role,
      'phone': phone,
      'email': email,
      ...permissions.toMap(),
      if (accessToken != null) 'access_token': accessToken,
    };
  }

  factory ClinicStaff.fromMap(Map<String, dynamic> map) {
    final permissionsMap = map['permissions'] is Map
        ? Map<String, dynamic>.from(map['permissions'] as Map)
        : <String, dynamic>{};
    final mergedMap = <String, dynamic>{...permissionsMap, ...map};

    return ClinicStaff(
      id: map['id']?.toString(),
      clinicId: (map['clinic_id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      role: (map['role'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      email: (map['email'] ?? '').toString(),
      permissions: StaffPermissions.fromMap(mergedMap),
      accessToken: map['access_token']?.toString(),
    );
  }

  ClinicStaff copyWith({
    String? id,
    String? clinicId,
    String? name,
    String? role,
    String? phone,
    String? email,
    StaffPermissions? permissions,
    String? accessToken,
  }) {
    return ClinicStaff(
      id: id ?? this.id,
      clinicId: clinicId ?? this.clinicId,
      name: name ?? this.name,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      permissions: permissions ?? this.permissions,
      accessToken: accessToken ?? this.accessToken,
    );
  }
}
