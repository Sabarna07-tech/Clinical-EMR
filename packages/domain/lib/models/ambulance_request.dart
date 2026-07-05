/// A patient/staff ambulance booking and its dispatch lifecycle record.
///
/// Lifecycle statuses:
///   requested → assigned → dispatched → en_route_to_pickup → arrived_at_pickup
///   → patient_loaded → en_route_to_destination → completed | cancelled
class AmbulanceRequest {
  final String? id;
  final String? clinicId;
  final String? patientId;
  final String? requestedByType;
  final String? requestedById;
  final String? ambulanceId;
  final String vehicleType;
  final String requestType; // emergency | scheduled | non_emergency
  final String priority; // critical | high | normal
  final String status;
  final String pickupAddress;
  final double? pickupLat;
  final double? pickupLng;
  final String? destinationFacilityId;
  final String? destinationAddress;
  final double? destinationLat;
  final double? destinationLng;
  final String contactPhone;
  final String? chiefComplaint;
  final String? notes;
  final String? scheduledAt;
  final double? distanceKm;
  final double? estimatedFare;
  final double? finalFare;
  final String? invoiceId;
  final String? cancellationReason;
  final String? requestedAt;
  final String? assignedAt;
  final String? dispatchedAt;
  final String? arrivedAt;
  final String? loadedAt;
  final String? completedAt;
  final String? cancelledAt;

  AmbulanceRequest({
    this.id,
    this.clinicId,
    this.patientId,
    this.requestedByType,
    this.requestedById,
    this.ambulanceId,
    this.vehicleType = 'BLS',
    this.requestType = 'emergency',
    this.priority = 'normal',
    this.status = 'requested',
    required this.pickupAddress,
    this.pickupLat,
    this.pickupLng,
    this.destinationFacilityId,
    this.destinationAddress,
    this.destinationLat,
    this.destinationLng,
    required this.contactPhone,
    this.chiefComplaint,
    this.notes,
    this.scheduledAt,
    this.distanceKm,
    this.estimatedFare,
    this.finalFare,
    this.invoiceId,
    this.cancellationReason,
    this.requestedAt,
    this.assignedAt,
    this.dispatchedAt,
    this.arrivedAt,
    this.loadedAt,
    this.completedAt,
    this.cancelledAt,
  });

  /// True once the trip has reached a terminal state.
  bool get isTerminal => status == 'completed' || status == 'cancelled';

  /// True while the request is live and can be tracked / cancelled.
  bool get isActive => !isTerminal;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'patient_id': patientId,
      'requested_by_type': requestedByType,
      'requested_by_id': requestedById,
      'ambulance_id': ambulanceId,
      'vehicle_type': vehicleType,
      'request_type': requestType,
      'priority': priority,
      'status': status,
      'pickup_address': pickupAddress,
      'pickup_lat': pickupLat,
      'pickup_lng': pickupLng,
      'destination_facility_id': destinationFacilityId,
      'destination_address': destinationAddress,
      'destination_lat': destinationLat,
      'destination_lng': destinationLng,
      'contact_phone': contactPhone,
      'chief_complaint': chiefComplaint,
      'notes': notes,
      'scheduled_at': scheduledAt,
      'distance_km': distanceKm,
      'estimated_fare': estimatedFare,
      'final_fare': finalFare,
      'invoice_id': invoiceId,
      'cancellation_reason': cancellationReason,
      'requested_at': requestedAt,
      'assigned_at': assignedAt,
      'dispatched_at': dispatchedAt,
      'arrived_at': arrivedAt,
      'loaded_at': loadedAt,
      'completed_at': completedAt,
      'cancelled_at': cancelledAt,
    };
  }

  factory AmbulanceRequest.fromMap(Map<String, dynamic> map) {
    double? d(dynamic v) => (v as num?)?.toDouble();
    return AmbulanceRequest(
      id: map['id']?.toString(),
      clinicId: map['clinic_id']?.toString(),
      patientId: map['patient_id']?.toString(),
      requestedByType: map['requested_by_type']?.toString(),
      requestedById: map['requested_by_id']?.toString(),
      ambulanceId: map['ambulance_id']?.toString(),
      vehicleType: map['vehicle_type']?.toString() ?? 'BLS',
      requestType: map['request_type']?.toString() ?? 'emergency',
      priority: map['priority']?.toString() ?? 'normal',
      status: map['status']?.toString() ?? 'requested',
      pickupAddress: map['pickup_address']?.toString() ?? '',
      pickupLat: d(map['pickup_lat']),
      pickupLng: d(map['pickup_lng']),
      destinationFacilityId: map['destination_facility_id']?.toString(),
      destinationAddress: map['destination_address']?.toString(),
      destinationLat: d(map['destination_lat']),
      destinationLng: d(map['destination_lng']),
      contactPhone: map['contact_phone']?.toString() ?? '',
      chiefComplaint: map['chief_complaint']?.toString(),
      notes: map['notes']?.toString(),
      scheduledAt: map['scheduled_at']?.toString(),
      distanceKm: d(map['distance_km']),
      estimatedFare: d(map['estimated_fare']),
      finalFare: d(map['final_fare']),
      invoiceId: map['invoice_id']?.toString(),
      cancellationReason: map['cancellation_reason']?.toString(),
      requestedAt: map['requested_at']?.toString(),
      assignedAt: map['assigned_at']?.toString(),
      dispatchedAt: map['dispatched_at']?.toString(),
      arrivedAt: map['arrived_at']?.toString(),
      loadedAt: map['loaded_at']?.toString(),
      completedAt: map['completed_at']?.toString(),
      cancelledAt: map['cancelled_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => toMap();
  factory AmbulanceRequest.fromJson(Map<String, dynamic> json) =>
      AmbulanceRequest.fromMap(json);
}
