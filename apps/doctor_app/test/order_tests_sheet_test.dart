import 'package:clinic_domain/models/lab_order.dart';
import 'package:clinic_emr/screens/order_tests_sheet.dart';
import 'package:clinic_emr/services/api_lab_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLabService extends ApiLabService {
  bool ordered = false;
  @override
  Future<List<LabTest>> catalog() async => const [LabTest(id: 'cbc', name: 'Complete blood count')];
  @override
  Future<void> createOrder({required String patientId, required String visitId, required List<String> testIds}) async {
    ordered = patientId == 'patient' && visitId == 'visit' && testIds.single == 'cbc';
  }
}

void main() {
  testWidgets('orders selected test from a visit', (tester) async {
    final service = _FakeLabService();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OrderTestsSheet(patientId: 'patient', visitId: 'visit', service: service))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Complete blood count'));
    await tester.pump();
    await tester.tap(find.text('Order selected tests'));
    await tester.pumpAndSettle();
    expect(service.ordered, isTrue);
  });
}
