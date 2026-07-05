import 'package:clinic_domain/clinic_domain.dart';
import 'package:flutter/foundation.dart';

import '../services/api_ambulance_service.dart';

/// State for ambulance booking, the current active trip, and history.
///
/// Follows the ChangeNotifier pattern used by [PatientDashboardProvider].
class AmbulanceProvider extends ChangeNotifier {
  AmbulanceProvider({ApiAmbulanceService? service})
      : _service = service ?? ApiAmbulanceService();

  final ApiAmbulanceService _service;

  bool _isLoadingTypes = false;
  bool _isEstimating = false;
  bool _isBooking = false;
  bool _isLoadingHistory = false;
  bool _isTracking = false;
  String? _error;

  List<AmbulanceVehicleType> _types = [];
  AmbulanceFareEstimate? _estimate;
  List<AmbulanceRequest> _requests = [];
  AmbulanceRequest? _activeRequest;
  AmbulanceTracking? _tracking;

  bool get isLoadingTypes => _isLoadingTypes;
  bool get isEstimating => _isEstimating;
  bool get isBooking => _isBooking;
  bool get isLoadingHistory => _isLoadingHistory;
  bool get isTracking => _isTracking;
  String? get error => _error;

  List<AmbulanceVehicleType> get types => _types;
  AmbulanceFareEstimate? get estimate => _estimate;
  List<AmbulanceRequest> get requests => _requests;
  AmbulanceRequest? get activeRequest => _activeRequest;
  AmbulanceTracking? get tracking => _tracking;

  /// The single in-progress request, if any (newest non-terminal one).
  AmbulanceRequest? get inProgressRequest {
    for (final r in _requests) {
      if (r.isActive) return r;
    }
    return null;
  }

  Future<void> loadTypes() async {
    _isLoadingTypes = true;
    _error = null;
    notifyListeners();
    _types = await _service.getTypes();
    _isLoadingTypes = false;
    notifyListeners();
  }

  Future<void> estimateFare({
    required String vehicleType,
    double? pickupLat,
    double? pickupLng,
    double? destinationLat,
    double? destinationLng,
    double? distanceKm,
  }) async {
    _isEstimating = true;
    notifyListeners();
    _estimate = await _service.estimateFare(
      vehicleType: vehicleType,
      distanceKm: distanceKm,
      pickupLat: pickupLat,
      pickupLng: pickupLng,
      destinationLat: destinationLat,
      destinationLng: destinationLng,
    );
    _isEstimating = false;
    notifyListeners();
  }

  void clearEstimate() {
    _estimate = null;
    notifyListeners();
  }

  Future<AmbulanceRequest?> book({
    required String vehicleType,
    required String requestType,
    required String pickupAddress,
    required String contactPhone,
    double? pickupLat,
    double? pickupLng,
    String? destinationAddress,
    double? destinationLat,
    double? destinationLng,
    String? chiefComplaint,
    String? scheduledAt,
    String priority = 'normal',
  }) async {
    _isBooking = true;
    _error = null;
    notifyListeners();
    try {
      final request = await _service.createRequest(
        vehicleType: vehicleType,
        requestType: requestType,
        pickupAddress: pickupAddress,
        contactPhone: contactPhone,
        pickupLat: pickupLat,
        pickupLng: pickupLng,
        destinationAddress: destinationAddress,
        destinationLat: destinationLat,
        destinationLng: destinationLng,
        chiefComplaint: chiefComplaint,
        scheduledAt: scheduledAt,
        priority: priority,
      );
      if (request == null) {
        _error = 'Unable to request an ambulance. Please try again.';
        return null;
      }
      _activeRequest = request;
      _requests = <AmbulanceRequest>[request, ..._requests];
      return request;
    } finally {
      _isBooking = false;
      notifyListeners();
    }
  }

  Future<void> loadHistory() async {
    _isLoadingHistory = true;
    notifyListeners();
    _requests = await _service.listRequests();
    _isLoadingHistory = false;
    notifyListeners();
  }

  Future<void> refreshRequest(String requestId) async {
    final updated = await _service.getRequest(requestId);
    if (updated == null) return;
    _activeRequest = updated;
    _requests = _requests
        .map((r) => r.id == requestId ? updated : r)
        .toList(growable: false);
    notifyListeners();
  }

  Future<void> loadTracking(String requestId) async {
    _isTracking = true;
    notifyListeners();
    _tracking = await _service.track(requestId);
    _isTracking = false;
    notifyListeners();
  }

  Future<bool> cancel(String requestId, String reason) async {
    final updated = await _service.cancelRequest(requestId, reason);
    if (updated == null) {
      _error = 'Unable to cancel the request.';
      notifyListeners();
      return false;
    }
    _activeRequest = updated;
    _requests = _requests
        .map((r) => r.id == requestId ? updated : r)
        .toList(growable: false);
    notifyListeners();
    return true;
  }

  Future<Uri> trackingSocketUri(String requestId) =>
      _service.trackingSocketUri(requestId);
}
