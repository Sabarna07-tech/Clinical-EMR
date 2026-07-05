/// A fleet ambulance vehicle registered to a clinic.
class Ambulance {
  final String? id;
  final String? clinicId;
  final String? branchId;
  final String registrationNumber;
  final String vehicleType; // BLS | ALS | ICU | PTV | NEONATAL | MORTUARY
  final String status; // available | on_trip | maintenance | offline
  final String? driverId;
  final String? driverName;
  final String? driverPhone;
  final double? currentLat;
  final double? currentLng;
  final String? lastLocationAt;
  final int capacity;
  final Map<String, dynamic> equipment;
  final double baseFare;
  final double perKmRate;
  final bool isActive;

  Ambulance({
    this.id,
    this.clinicId,
    this.branchId,
    required this.registrationNumber,
    this.vehicleType = 'BLS',
    this.status = 'available',
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.currentLat,
    this.currentLng,
    this.lastLocationAt,
    this.capacity = 1,
    this.equipment = const {},
    this.baseFare = 0,
    this.perKmRate = 0,
    this.isActive = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'branch_id': branchId,
      'registration_number': registrationNumber,
      'vehicle_type': vehicleType,
      'status': status,
      'driver_id': driverId,
      'driver_name': driverName,
      'driver_phone': driverPhone,
      'current_lat': currentLat,
      'current_lng': currentLng,
      'last_location_at': lastLocationAt,
      'capacity': capacity,
      'equipment': equipment,
      'base_fare': baseFare,
      'per_km_rate': perKmRate,
      'is_active': isActive,
    };
  }

  factory Ambulance.fromMap(Map<String, dynamic> map) {
    return Ambulance(
      id: map['id']?.toString(),
      clinicId: map['clinic_id']?.toString(),
      branchId: map['branch_id']?.toString(),
      registrationNumber: map['registration_number']?.toString() ?? '',
      vehicleType: map['vehicle_type']?.toString() ?? 'BLS',
      status: map['status']?.toString() ?? 'available',
      driverId: map['driver_id']?.toString(),
      driverName: map['driver_name']?.toString(),
      driverPhone: map['driver_phone']?.toString(),
      currentLat: (map['current_lat'] as num?)?.toDouble(),
      currentLng: (map['current_lng'] as num?)?.toDouble(),
      lastLocationAt: map['last_location_at']?.toString(),
      capacity: (map['capacity'] as num?)?.toInt() ?? 1,
      equipment: (map['equipment'] as Map?)?.cast<String, dynamic>() ?? const {},
      baseFare: (map['base_fare'] as num?)?.toDouble() ?? 0,
      perKmRate: (map['per_km_rate'] as num?)?.toDouble() ?? 0,
      isActive: map['is_active'] as bool? ?? true,
    );
  }

  // JSON aliases for API (de)serialization.
  Map<String, dynamic> toJson() => toMap();
  factory Ambulance.fromJson(Map<String, dynamic> json) => Ambulance.fromMap(json);
}
