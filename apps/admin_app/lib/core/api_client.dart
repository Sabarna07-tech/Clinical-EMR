import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AdminApiClient {
  // Hardcoded for now based on doctor_app config, should ideally be in env
  static const String apiRoot = 'http://localhost:8000';
  static const String baseUrl = '$apiRoot/v1/admin';
  final _storage = const FlutterSecureStorage();

  Future<Map<String, String>> _getHeaders() async {
    final token = await _storage.read(key: 'jwt_token');
    if (token != null) {
      return {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };
    }
    return {'Content-Type': 'application/json'};
  }

  Future<dynamic> get(String endpoint) async {
    final response = await http.get(
      Uri.parse('$baseUrl$endpoint'),
      headers: await _getHeaders(),
    );
    return _handleResponse(response);
  }

  /// GET against the non-admin API surface (e.g. /v1/audit-logs).
  Future<dynamic> getV1(String endpoint) async {
    final response = await http.get(
      Uri.parse('$apiRoot/v1$endpoint'),
      headers: await _getHeaders(),
    );
    return _handleResponse(response);
  }

  Future<dynamic> post(String endpoint, Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse('$baseUrl$endpoint'),
      headers: await _getHeaders(),
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  Future<dynamic> patch(String endpoint, Map<String, dynamic> body) async {
    final response = await http.patch(
      Uri.parse('$baseUrl$endpoint'),
      headers: await _getHeaders(),
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  /// POST against the non-admin API surface (e.g. /v1/ambulance/...).
  Future<dynamic> postV1(String endpoint, Map<String, dynamic> body) async {
    final response = await http.post(
      Uri.parse('$apiRoot/v1$endpoint'),
      headers: await _getHeaders(),
      body: jsonEncode(body),
    );
    return _handleResponse(response);
  }

  /// PATCH against the non-admin API surface (e.g. dispatcher endpoints on
  /// /v1/ambulance/requests/{id}/assign and /status).
  Future<dynamic> patchV1(String endpoint, Map<String, dynamic> body) async {
    final response = await http.patch(
      Uri.parse('$apiRoot/v1$endpoint'),
      headers: await _getHeaders(),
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
