import 'dart:convert';
import 'package:clinic_domain/models/lab_order.dart';
import 'package:http/http.dart' as http;
import '../core/api_client.dart';
import '../core/api_config.dart';

class ApiLabService {
  ApiLabService({http.Client? client}) : _client = client ?? sharedAuthHttpClient;
  final http.Client _client;
  Future<List<LabTest>> catalog() async {
    final response = await _client.get(Uri.parse('${ApiConfig.getBaseUrl()}/v1/lab/catalog?limit=100'));
    if (response.statusCode != 200) throw Exception('Could not load test catalog');
    return (jsonDecode(response.body) as List).map((e) => LabTest.fromJson(e as Map<String, dynamic>)).toList();
  }
  Future<void> createOrder({required String patientId, required String visitId, required List<String> testIds}) async {
    final response = await _client.post(Uri.parse('${ApiConfig.getBaseUrl()}/v1/lab/orders'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'patient_id': patientId, 'visit_id': visitId, 'test_ids': testIds}));
    if (response.statusCode != 201) throw Exception('Could not place lab order');
  }
}
