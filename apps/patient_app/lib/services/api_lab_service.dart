import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:clinic_domain/models/lab_order.dart';
import '../core/api_client.dart';
import '../core/api_config.dart';

class ApiLabService {
  ApiLabService({http.Client? client}) : _client = client ?? sharedAuthHttpClient;
  final http.Client _client;
  Future<List<LabOrder>> listMyOrders() async {
    final response = await _client.get(Uri.parse('${ApiConfig.getBaseUrl()}/v1/lab/orders?limit=100'));
    if (response.statusCode != 200) throw Exception('Could not load lab orders');
    return (jsonDecode(response.body) as List).map((e) => LabOrder.fromJson(e as Map<String, dynamic>)).toList();
  }
}
