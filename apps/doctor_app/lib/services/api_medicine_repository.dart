import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';

/// Domain model for a medicine from the remote `medicine_master` table.
///
/// The primary key [id] is an [int] because the table was imported from a CSV
/// and uses an integer PK — NOT a UUID like other domain entities.
class ApiMedicineMaster {
  final int id;
  final String name;
  final String? shortComposition1;
  final String? shortComposition2;
  final String? type;
  final String? manufacturerName;
  final bool isDiscontinued;
  final String? packSizeLabel;

  const ApiMedicineMaster({
    required this.id,
    required this.name,
    this.shortComposition1,
    this.shortComposition2,
    this.type,
    this.manufacturerName,
    this.isDiscontinued = false,
    this.packSizeLabel,
  });

  /// Combined salt composition, omitting null / "null" / empty values.
  String get genericName {
    final parts = [shortComposition1, shortComposition2]
        .where(
          (s) =>
              s != null &&
              s.trim().isNotEmpty &&
              s.trim().toLowerCase() != 'null',
        )
        .cast<String>()
        .toList();
    return parts.join(' + ');
  }

  /// Clinical prescription display label: "Brand Name (Salt Composition)".
  /// If no salt data exists, returns [name] only.
  String get displayLabel {
    final salts = genericName;
    return salts.isEmpty ? name : '$name ($salts)';
  }

  factory ApiMedicineMaster.fromJson(Map<String, dynamic> json) {
    return ApiMedicineMaster(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
      shortComposition1: json['short_composition1'] as String?,
      shortComposition2: json['short_composition2'] as String?,
      type: json['type'] as String?,
      manufacturerName: json['manufacturer_name'] as String?,
      isDiscontinued: (json['Is_discontinued'] as bool?) ?? false,
      packSizeLabel: json['pack_size_label'] as String?,
    );
  }
}

/// Calls [GET /v1/medicines/search?q={query}] and returns up to 20 matches.
class ApiMedicineRepository {
  ApiMedicineRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<Map<String, String>> _authHeaders() async {
    const secureStorage = FlutterSecureStorage();
    final token = await secureStorage.read(key: 'jwt_token');
    return {if (token != null) 'Authorization': 'Bearer $token'};
  }

  Future<List<ApiMedicineMaster>> searchMedicines(String query) async {
    if (query.length < 2) return [];

    final uri = Uri.parse(
      '$_baseUrl/v1/medicines/search',
    ).replace(queryParameters: {'q': query});

    try {
      final response = await _client.get(uri, headers: await _authHeaders());

      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'ApiMedicineRepository: search failed - ${response.statusCode}',
        );
        return [];
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) return [];

      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ApiMedicineMaster.fromJson)
          .toList();
    } catch (error, stackTrace) {
      AppLogger.e(
        'ApiMedicineRepository: searchMedicines error',
        error,
        stackTrace,
      );
      return [];
    }
  }
}
