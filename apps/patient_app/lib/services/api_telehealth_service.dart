import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/auth_http_client.dart';
import '../core/logger.dart';
import '../core/token_store.dart';

class ApiTelehealthService {
  /// Authorization + silent refresh/retry come from the shared [AuthHttpClient].
  ApiTelehealthService({http.Client? client}) : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
  };

  /// Only for the signaling URI below, which authenticates via a query param
  /// rather than an Authorization header.
  static const TokenStore _tokenStore = SecureTokenStore();

  String get _baseUrl => ApiConfig.getBaseUrl();

  /// Builds the WebSocket signaling URI for a session (auth via query token).
  Future<Uri> signalingUri(String sessionId) async {
    final token = await _tokenStore.readAccessToken() ?? '';
    final base = _baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    return Uri.parse('$base/v1/teleconsult/$sessionId/signal?token=$token');
  }

  /// Looks up the teleconsult session linked to an appointment, if any.
  Future<Map<String, dynamic>?> getSessionByAppointment(
    String appointmentId,
  ) async {
    final uri = Uri.parse(
      '$_baseUrl/v1/teleconsult/sessions/by-appointment/$appointmentId',
    );
    try {
      final response = await _client.get(uri, headers: _jsonHeaders);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (error, stackTrace) {
      AppLogger.e(
        'API Error: getSessionByAppointment failed',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<bool> endSession(String sessionId) async {
    final uri = Uri.parse('$_baseUrl/v1/teleconsult/sessions/$sessionId/end');
    try {
      final response = await _client.post(uri, headers: _jsonHeaders);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: endSession failed', error, stackTrace);
      return false;
    }
  }
}
