import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';

class ApiTelehealthService {
  ApiTelehealthService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<String?> _readToken() async {
    const storage = FlutterSecureStorage();
    return storage.read(key: 'jwt_token');
  }

  Future<Map<String, String>> _headers() async {
    final token = await _readToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Builds the WebSocket signaling URI for a session (auth via query token).
  Future<Uri> signalingUri(String sessionId) async {
    final token = await _readToken() ?? '';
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
      final response = await _client.get(uri, headers: await _headers());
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
      final response = await _client.post(uri, headers: await _headers());
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: endSession failed', error, stackTrace);
      return false;
    }
  }
}
