class LabResult {
  const LabResult({required this.value, required this.flag, this.unit, this.reportId});
  final String? value;
  final String? unit;
  final String flag;
  final String? reportId;
  factory LabResult.fromJson(Map<String, dynamic> json) => LabResult(value: json['value']?.toString(), unit: json['unit']?.toString(), flag: json['flag']?.toString() ?? 'normal', reportId: json['report_id']?.toString());
}

class LabOrderItem {
  const LabOrderItem({required this.id, required this.testId, required this.testName, required this.price, this.referenceRange, this.unit, this.result});
  final String id, testId, testName; final double price; final String? referenceRange, unit; final LabResult? result;
  factory LabOrderItem.fromJson(Map<String, dynamic> json) => LabOrderItem(id: json['id'].toString(), testId: json['test_id'].toString(), testName: json['test_name'].toString(), price: (json['price'] as num?)?.toDouble() ?? 0, referenceRange: json['reference_range']?.toString(), unit: json['unit']?.toString(), result: json['result'] is Map<String, dynamic> ? LabResult.fromJson(json['result']) : null);
}

class LabOrder {
  const LabOrder({required this.id, required this.status, required this.priority, required this.items});
  final String id, status, priority; final List<LabOrderItem> items;
  factory LabOrder.fromJson(Map<String, dynamic> json) => LabOrder(id: json['id'].toString(), status: json['status'].toString(), priority: json['priority'].toString(), items: ((json['items'] as List?) ?? []).map((e) => LabOrderItem.fromJson(e as Map<String, dynamic>)).toList());
}

class LabTest {
  const LabTest({required this.id, required this.name, this.specimen, this.referenceRange, this.unit});
  final String id, name; final String? specimen, referenceRange, unit;
  factory LabTest.fromJson(Map<String, dynamic> json) => LabTest(id: json['id'].toString(), name: json['name'].toString(), specimen: json['specimen']?.toString(), referenceRange: json['reference_range']?.toString(), unit: json['unit']?.toString());
}
