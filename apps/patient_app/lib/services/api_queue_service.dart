import 'dart:convert';

import 'package:clinic_domain/clinic_domain.dart';
import 'package:http/http.dart' as http;

import '../core/api_client.dart';
import '../core/api_config.dart';
import '../core/logger.dart';

/// HTTP client for the OPD queue service (`/v1/queue`), from the patient's
/// point of view: "my token" (position + rough wait).
///
/// Base URL from [ApiConfig]. Authorization (and silent token refresh + retry
/// on a 401) is handled by the shared [AuthHttpClient].
class ApiQueueService {
  ApiQueueService({http.Client? client}) : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  bool _ok(int code) => code >= 200 && code < 300;

  /// The calling patient's own (most recent) token for today, or null if
  /// they don't have one — a 404 here is the normal "no token today" case,
  /// not an error worth surfacing.
  Future<QueueToken?> myToken() async {
    final uri = Uri.parse('$_baseUrl/v1/queue/tokens/me');
    try {
      final response = await _client.get(uri);
      if (response.statusCode == 404) return null;
      if (!_ok(response.statusCode)) {
        AppLogger.e('API Error: myToken ${response.statusCode} ${response.body}');
        return null;
      }
      final decoded = jsonDecode(response.body);
      return decoded is Map<String, dynamic> ? QueueToken.fromJson(decoded) : null;
    } catch (error, stackTrace) {
      AppLogger.e('API Error: myToken failed', error, stackTrace);
      return null;
    }
  }
}
