import 'dart:convert';
import 'package:clinic_api_client/api_client.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'logger.dart';

/// Re-exported so services keep a single import for [AuthHttpClient],
/// [SessionExpiredException], [TokenStore] and friends.
export 'package:clinic_api_client/api_client.dart';

/// Bridges the app-agnostic package to this app's [AppLogger].
class _AppAuthLogger implements AuthLogger {
  const _AppAuthLogger();

  @override
  void info(String message) => AppLogger.i(message);

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      AppLogger.e(message, error, stackTrace);
}

/// Process-wide authenticated client for admin_app.
///
/// [AdminApiClient] (and, going forward, the typed services in `lib/services/`)
/// default to this so every authenticated request gets silent refresh and
/// retry without each call site having to plumb a client through. Tests
/// inject their own client instead.
///
/// `onSessionExpired` is wired in `main.dart` to `AuthProvider.handleSessionExpired`.
final AuthHttpClient sharedAuthHttpClient = AuthHttpClient(
  baseUrl: ApiConfig.getBaseUrl,
  logger: const _AppAuthLogger(),
);

class AdminApiClient {
  AdminApiClient({http.Client? client}) : _client = client ?? sharedAuthHttpClient;

  final http.Client _client;

  String get apiRoot => ApiConfig.getBaseUrl();
  String get baseUrl => '$apiRoot/v1/admin';

  Map<String, String> get _headers => const {'Content-Type': 'application/json'};

  Future<dynamic> get(String endpoint) async {
    final response = await _client.get(
      Uri.parse('$baseUrl$endpoint'),
      headers: _headers,
    );
    return _handleResponse(response);
  }

  /// GET against the non-admin API surface (e.g. /v1/audit-logs).
  Future<dynamic> getV1(String endpoint) async {
    final response = await _client.get(
      Uri.parse('$apiRoot/v1$endpoint'),
      headers: _headers,
    );
    return _handleResponse(response);
  }

  Future<dynamic> post(String endpoint, Map<String, dynamic> body) async {
    final response = await _client.post(
      Uri.parse('$baseUrl$endpoint'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  Future<dynamic> patch(String endpoint, Map<String, dynamic> body) async {
    final response = await _client.patch(
      Uri.parse('$baseUrl$endpoint'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  /// POST against the non-admin API surface (e.g. /v1/ambulance/...).
  Future<dynamic> postV1(String endpoint, Map<String, dynamic> body) async {
    final response = await _client.post(
      Uri.parse('$apiRoot/v1$endpoint'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  /// PATCH against the non-admin API surface (e.g. dispatcher endpoints on
  /// /v1/ambulance/requests/{id}/assign and /status).
  Future<dynamic> patchV1(String endpoint, Map<String, dynamic> body) async {
    final response = await _client.patch(
      Uri.parse('$apiRoot/v1$endpoint'),
      headers: _headers,
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  dynamic _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isNotEmpty) {
        return jsonDecode(response.body);
      }
      return null;
    } else {
      throw Exception('API Error ${response.statusCode}: ${response.body}');
    }
  }
}
