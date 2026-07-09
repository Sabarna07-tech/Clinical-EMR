import 'dart:convert';

import 'package:clinic_domain/clinic_domain.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/auth_http_client.dart';
import '../core/logger.dart';
import '../core/token_store.dart';

/// HTTP client for the ambulance service (`/v1/ambulance`).
///
/// Base URL from [ApiConfig]. Authorization (and silent token refresh + retry on
/// a 401) is handled by the shared [AuthHttpClient].
class ApiAmbulanceService {
  ApiAmbulanceService({http.Client? client})
      : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
  };

  /// Only for the WebSocket URI below, which authenticates via a query param
  /// rather than an Authorization header.
  static const TokenStore _tokenStore = SecureTokenStore();

  String get _baseUrl => ApiConfig.getBaseUrl();

  bool _ok(int code) => code >= 200 && code < 300;

  /// Available vehicle types for the clinic with fare rates + availability.
  Future<List<AmbulanceVehicleType>> getTypes() async {
    final uri = Uri.parse('$_baseUrl/v1/ambulance/types');
    try {
      final response = await _client.get(uri, headers: _jsonHeaders);
      if (!_ok(response.statusCode)) {
        AppLogger.e('API Error: getTypes ${response.statusCode} ${response.body}');
        return const [];
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(AmbulanceVehicleType.fromJson)
          .toList(growable: false);
    } catch (error, stackTrace) {
      AppLogger.e('API Error: getTypes failed', error, stackTrace);
      return const [];
    }
  }

  /// Fare estimate for a vehicle type + distance (or pickup/destination coords).
  Future<AmbulanceFareEstimate?> estimateFare({
    required String vehicleType,
    double? distanceKm,
    double? pickupLat,
    double? pickupLng,
    double? destinationLat,
    double? destinationLng,
  }) async {
    final uri = Uri.parse('$_baseUrl/v1/ambulance/estimate');
    final body = <String, dynamic>{
      'vehicle_type': vehicleType,
      'distance_km': ?distanceKm,
      'pickup_lat': ?pickupLat,
      'pickup_lng': ?pickupLng,
      'destination_lat': ?destinationLat,
      'destination_lng': ?destinationLng,
    };
    try {
      final response = await _client.post(
        uri,
        headers: _jsonHeaders,
        body: jsonEncode(body),
      );
      if (!_ok(response.statusCode)) {
        AppLogger.e('API Error: estimateFare ${response.statusCode} ${response.body}');
        return null;
      }
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic>
          ? AmbulanceFareEstimate.fromJson(decoded)
          : null;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: estimateFare failed', error, stackTrace);
      return null;
    }
  }

  /// Create a booking. Returns the created request, or null on failure.
  Future<AmbulanceRequest?> createRequest({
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
    final uri = Uri.parse('$_baseUrl/v1/ambulance/requests');
    final body = <String, dynamic>{
      'vehicle_type': vehicleType,
      'request_type': requestType,
      'pickup_address': pickupAddress,
      'contact_phone': contactPhone,
      'priority': priority,
      'pickup_lat': ?pickupLat,
      'pickup_lng': ?pickupLng,
      'destination_address': ?destinationAddress,
      'destination_lat': ?destinationLat,
      'destination_lng': ?destinationLng,
      'chief_complaint': ?chiefComplaint,
      'scheduled_at': ?scheduledAt,
    };
    try {
      final response = await _client.post(
        uri,
        headers: _jsonHeaders,
        body: jsonEncode(body),
      );
      if (!_ok(response.statusCode)) {
        AppLogger.e('API Error: createRequest ${response.statusCode} ${response.body}');
        return null;
      }
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic>
          ? AmbulanceRequest.fromJson(decoded)
          : null;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: createRequest failed', error, stackTrace);
      return null;
    }
  }

  /// List the patient's own ambulance requests (newest first).
  Future<List<AmbulanceRequest>> listRequests() async {
    final uri = Uri.parse('$_baseUrl/v1/ambulance/requests');
    try {
      final response = await _client.get(uri, headers: _jsonHeaders);
      if (!_ok(response.statusCode)) {
        AppLogger.e('API Error: listRequests ${response.statusCode} ${response.body}');
        return const [];
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(AmbulanceRequest.fromJson)
          .toList(growable: false);
    } catch (error, stackTrace) {
      AppLogger.e('API Error: listRequests failed', error, stackTrace);
      return const [];
    }
  }

  Future<AmbulanceRequest?> getRequest(String requestId) async {
    final uri = Uri.parse('$_baseUrl/v1/ambulance/requests/$requestId');
    try {
      final response = await _client.get(uri, headers: _jsonHeaders);
      if (!_ok(response.statusCode)) return null;
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic>
          ? AmbulanceRequest.fromJson(decoded)
          : null;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: getRequest failed', error, stackTrace);
      return null;
    }
  }

  Future<AmbulanceRequest?> cancelRequest(String requestId, String reason) async {
    final uri = Uri.parse('$_baseUrl/v1/ambulance/requests/$requestId/cancel');
    try {
      final response = await _client.patch(
        uri,
        headers: _jsonHeaders,
        body: jsonEncode({'reason': reason}),
      );
      if (!_ok(response.statusCode)) {
        AppLogger.e('API Error: cancelRequest ${response.statusCode} ${response.body}');
        return null;
      }
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic>
          ? AmbulanceRequest.fromJson(decoded)
          : null;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: cancelRequest failed', error, stackTrace);
      return null;
    }
  }

  /// Polling fallback: latest location, status, ETA, driver contact.
  Future<AmbulanceTracking?> track(String requestId) async {
    final uri = Uri.parse('$_baseUrl/v1/ambulance/requests/$requestId/track');
    try {
      final response = await _client.get(uri, headers: _jsonHeaders);
      if (!_ok(response.statusCode)) return null;
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic>
          ? AmbulanceTracking.fromJson(decoded)
          : null;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: track failed', error, stackTrace);
      return null;
    }
  }

  /// WebSocket URI for live tracking (auth via `?token=` query param).
  Future<Uri> trackingSocketUri(String requestId) async {
    final token = await _tokenStore.readAccessToken() ?? '';
    final base = _baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    return Uri.parse('$base/v1/ambulance/track/$requestId/ws?token=$token');
  }
}
