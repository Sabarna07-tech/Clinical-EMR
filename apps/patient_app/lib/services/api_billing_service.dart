import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/api_config.dart';
import '../core/logger.dart';

class PatientInvoice {
  const PatientInvoice({
    required this.id,
    required this.totalAmount,
    required this.paidAmount,
    required this.status,
    required this.createdAt,
    this.notes,
    this.lineItems = const [],
  });

  final String id;
  final double totalAmount;
  final double paidAmount;
  final String status;
  final String createdAt;
  final String? notes;
  final List<Map<String, dynamic>> lineItems;

  double get outstanding => totalAmount - paidAmount;
  bool get isPayable => status == 'issued' || status == 'partially_paid' || status == 'draft';

  factory PatientInvoice.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic value) {
      if (value is num) return value.toDouble();
      return double.tryParse('$value') ?? 0;
    }

    return PatientInvoice(
      id: '${json['id']}',
      totalAmount: toDouble(json['total_amount']),
      paidAmount: toDouble(json['paid_amount']),
      status: '${json['status'] ?? 'draft'}',
      createdAt: '${json['created_at'] ?? ''}',
      notes: json['notes']?.toString(),
      lineItems: (json['line_items'] is List)
          ? (json['line_items'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : const [],
    );
  }
}

class PaymentIntentDetails {
  const PaymentIntentDetails({
    required this.clientSecret,
    this.publishableKey,
  });

  final String clientSecret;
  final String? publishableKey;
}

class ApiBillingService {
  ApiBillingService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String get _baseUrl => ApiConfig.getBaseUrl();

  Future<Map<String, String>> _headers() async {
    const storage = FlutterSecureStorage();
    final token = await storage.read(key: 'jwt_token');
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<List<PatientInvoice>> getMyInvoices() async {
    final uri = Uri.parse('$_baseUrl/v1/invoices/');
    try {
      final response = await _client.get(uri, headers: await _headers());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: getMyInvoices failed - ${response.statusCode} ${response.body}',
        );
        return const [];
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PatientInvoice.fromJson)
          .toList(growable: false);
    } catch (error, stackTrace) {
      AppLogger.e('API Error: getMyInvoices request failed', error, stackTrace);
      return const [];
    }
  }

  Future<PaymentIntentDetails?> createPayIntent(String invoiceId) async {
    final uri = Uri.parse('$_baseUrl/v1/invoices/$invoiceId/pay-intent');
    try {
      final response = await _client.post(uri, headers: await _headers());
      if (response.statusCode < 200 || response.statusCode >= 300) {
        AppLogger.e(
          'API Error: createPayIntent failed - ${response.statusCode} ${response.body}',
        );
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['client_secret'] == null) return null;
      return PaymentIntentDetails(
        clientSecret: '${decoded['client_secret']}',
        publishableKey: decoded['publishable_key']?.toString(),
      );
    } catch (error, stackTrace) {
      AppLogger.e('API Error: createPayIntent request failed', error, stackTrace);
      return null;
    }
  }
}
