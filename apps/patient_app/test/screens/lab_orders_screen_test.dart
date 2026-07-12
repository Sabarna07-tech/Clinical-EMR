import 'package:clinic_domain/models/lab_order.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patient_app/screens/lab_orders_screen.dart';
import 'package:patient_app/services/api_lab_service.dart';

class _FakeLabService extends ApiLabService {
  @override
  Future<List<LabOrder>> listMyOrders() async => const [
        LabOrder(id: '1', status: 'resulted', priority: 'routine', items: [
          LabOrderItem(id: 'item', testId: 'test', testName: 'Haemoglobin', price: 0, result: LabResult(value: '160', unit: 'g/L', flag: 'critical')),
        ]),
      ];
}

void main() {
  testWidgets('shows patient lab result and abnormal flag', (tester) async {
    await tester.pumpWidget(MaterialApp(home: LabOrdersScreen(service: _FakeLabService())));
    await tester.pumpAndSettle();
    expect(find.text('Haemoglobin'), findsOneWidget);
    expect(find.text('CRITICAL'), findsOneWidget);
  });
}
