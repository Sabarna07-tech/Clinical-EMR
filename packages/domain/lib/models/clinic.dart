class Clinic {
  final String id; // UUID
  final String clinicName;
  final String clinicAddress;
  final String clinicPhone;
  final String? email;
  final String? logoPath;
  final double? consultationFee;
  final String createdAt;
  final String updatedAt;
  final int isDeleted;
  final int isSynced;
  final String syncStatus;

  // Phase 22: Clinic Discoverability Fields
  final String? mapDisplayAddress;
  final String? city;
  final String? state;
  final String? pincode;
  final String? geoPlaceholder; // "lat,lng" for map integrations
  final String? clinicTimings; // e.g. "Mon-Fri 9AM-5PM" or JSON
  final int walkInSupported; // 0 = false, 1 = true
  final int appointmentOnlyFlag; // 0 = false, 1 = true

  Clinic({
    required this.id,
    required this.clinicName,
    required this.clinicAddress,
    required this.clinicPhone,
    this.email,
    this.logoPath,
    this.consultationFee,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = 0,
    this.isSynced = 0,
    this.syncStatus = 'pending',
    this.mapDisplayAddress,
    this.city,
    this.state,
    this.pincode,
    this.geoPlaceholder,
    this.clinicTimings,
    this.walkInSupported = 1,
    this.appointmentOnlyFlag = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'clinic_name': clinicName,
    'clinic_address': clinicAddress,
    'clinic_phone': clinicPhone,
    'email': email,
    'logo_path': logoPath,
    'consultation_fee': consultationFee,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'is_deleted': isDeleted,
    'is_synced': isSynced,
    'sync_status': syncStatus,
    'map_display_address': mapDisplayAddress,
    'city': city,
    'state': state,
    'pincode': pincode,
    'geo_placeholder': geoPlaceholder,
    'clinic_timings': clinicTimings,
    'walk_in_supported': walkInSupported,
    'appointment_only_flag': appointmentOnlyFlag,
  };

  factory Clinic.fromMap(Map<String, dynamic> map) => Clinic(
    id: map['id'],
    clinicName: map['clinic_name'] ?? map['name'] ?? '', // Fallback to 'name'
    clinicAddress: map['clinic_address'] ?? map['address'] ?? '',
    clinicPhone: map['clinic_phone'] ?? map['phone'] ?? '',
    email: map['email'],
    logoPath: map['logo_path'],
    consultationFee: map['consultation_fee'] != null ? (map['consultation_fee'] as num).toDouble() : null,
    createdAt: map['created_at'] ?? DateTime.now().toIso8601String(),
    updatedAt: map['updated_at'] ?? DateTime.now().toIso8601String(),
    isDeleted: map['is_deleted'] ?? 0,
    isSynced: map['is_synced'] ?? 0,
    syncStatus: map['sync_status'] ?? 'pending',
    mapDisplayAddress: map['map_display_address'],
    city: map['city'],
    state: map['state'],
    pincode: map['pincode'],
    geoPlaceholder: map['geo_placeholder'],
    clinicTimings: map['clinic_timings'],
    walkInSupported: map['walk_in_supported'] ?? 1,
    appointmentOnlyFlag: map['appointment_only_flag'] ?? 0,
  );
}
