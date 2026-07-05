/// A vehicle-type option shown on the "choose a type" booking screen,
/// with the clinic's fare rates and live availability count.
class AmbulanceVehicleType {
  final String type; // BLS | ALS | ICU | PTV | NEONATAL | MORTUARY
  final String label;
  final double baseFare;
  final double perKmRate;
  final int availableCount;

  AmbulanceVehicleType({
    required this.type,
    required this.label,
    this.baseFare = 0,
    this.perKmRate = 0,
    this.availableCount = 0,
  });

  bool get isAvailable => availableCount > 0;

  Map<String, dynamic> toMap() {
    return {
      'type': type,
      'label': label,
      'base_fare': baseFare,
      'per_km_rate': perKmRate,
      'available_count': availableCount,
    };
  }

  factory AmbulanceVehicleType.fromMap(Map<String, dynamic> map) {
    return AmbulanceVehicleType(
      type: map['type']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      baseFare: (map['base_fare'] as num?)?.toDouble() ?? 0,
      perKmRate: (map['per_km_rate'] as num?)?.toDouble() ?? 0,
      availableCount: (map['available_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => toMap();
  factory AmbulanceVehicleType.fromJson(Map<String, dynamic> json) =>
      AmbulanceVehicleType.fromMap(json);
}

/// Fare estimate returned by the `/v1/ambulance/estimate` endpoint.
class AmbulanceFareEstimate {
  final String vehicleType;
  final double baseFare;
  final double perKmRate;
  final double distanceKm;
  final double estimatedFare;

  AmbulanceFareEstimate({
    required this.vehicleType,
    required this.baseFare,
    required this.perKmRate,
    required this.distanceKm,
    required this.estimatedFare,
  });

  factory AmbulanceFareEstimate.fromMap(Map<String, dynamic> map) {
    return AmbulanceFareEstimate(
      vehicleType: map['vehicle_type']?.toString() ?? '',
      baseFare: (map['base_fare'] as num?)?.toDouble() ?? 0,
      perKmRate: (map['per_km_rate'] as num?)?.toDouble() ?? 0,
      distanceKm: (map['distance_km'] as num?)?.toDouble() ?? 0,
      estimatedFare: (map['estimated_fare'] as num?)?.toDouble() ?? 0,
    );
  }

  factory AmbulanceFareEstimate.fromJson(Map<String, dynamic> json) =>
      AmbulanceFareEstimate.fromMap(json);
}

/// Live tracking snapshot returned by `/requests/{id}/track`.
class AmbulanceTracking {
  final String? requestId;
  final String status;
  final double? lat;
  final double? lng;
  final String? lastLocationAt;
  final double? etaMinutes;
  final String? ambulanceRegistration;
  final String? driverName;
  final String? driverPhone;

  AmbulanceTracking({
    this.requestId,
    required this.status,
    this.lat,
    this.lng,
    this.lastLocationAt,
    this.etaMinutes,
    this.ambulanceRegistration,
    this.driverName,
    this.driverPhone,
  });

  factory AmbulanceTracking.fromMap(Map<String, dynamic> map) {
    double? d(dynamic v) => (v as num?)?.toDouble();
    return AmbulanceTracking(
      requestId: map['request_id']?.toString(),
      status: map['status']?.toString() ?? 'requested',
      lat: d(map['lat']),
      lng: d(map['lng']),
      lastLocationAt: map['last_location_at']?.toString(),
      etaMinutes: d(map['eta_minutes']),
      ambulanceRegistration: map['ambulance_registration']?.toString(),
      driverName: map['driver_name']?.toString(),
      driverPhone: map['driver_phone']?.toString(),
    );
  }

  factory AmbulanceTracking.fromJson(Map<String, dynamic> json) =>
      AmbulanceTracking.fromMap(json);
}
